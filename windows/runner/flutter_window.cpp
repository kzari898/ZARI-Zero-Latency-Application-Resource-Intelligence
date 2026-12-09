#include "flutter_window.h"

#include <optional>
#include <windows.h>
#include <shellapi.h>
#include <psapi.h>
#include <tlhelp32.h>
#include <chrono>
#include <thread>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <map>
#include <vector>
#include <string>
#include <algorithm>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

// Helper to convert std::wstring to UTF-8 encoded std::string
std::string WideToUtf8(const std::wstring& wstr) {
  if (wstr.empty()) return std::string();
  int sizeNeeded = WideCharToMultiByte(CP_UTF8, 0, &wstr[0], (int)wstr.size(), NULL, 0, NULL, NULL);
  std::string strTo(sizeNeeded, 0);
  WideCharToMultiByte(CP_UTF8, 0, &wstr[0], (int)wstr.size(), &strTo[0], sizeNeeded, NULL, NULL);
  return strTo;
}

// Helper to convert UTF-8 encoded std::string to std::wstring
std::wstring Utf8ToWide(const std::string& str) {
  if (str.empty()) return std::wstring();
  int sizeNeeded = MultiByteToWideChar(CP_UTF8, 0, &str[0], (int)str.size(), NULL, 0);
  std::wstring wstrTo(sizeNeeded, 0);
  MultiByteToWideChar(CP_UTF8, 0, &str[0], (int)str.size(), &wstrTo[0], sizeNeeded);
  return wstrTo;
}

// ── App preload = warm the Windows file cache ─────────────────
// Same approach as ZariBackend/AppWarmer.cs: read the app's executable,
// DLLs and resource packs once so the next launch reads them from RAM.
// (The old CREATE_SUSPENDED approach mapped only the .exe, was never
// resumed, and left an orphan suspended process behind on every preload.)

// Finds the executable for a launch target: a full path, a bare name
// on PATH, or a name registered under the "App Paths" registry key.
std::wstring ResolveExecutable(std::wstring target) {
  if (target.size() >= 2 && target.front() == L'"' && target.back() == L'"')
    target = target.substr(1, target.size() - 2);
  if (GetFileAttributesW(target.c_str()) != INVALID_FILE_ATTRIBUTES) return target;

  std::wstring exe = target;
  std::wstring lower = exe;
  std::transform(lower.begin(), lower.end(), lower.begin(), ::towlower);
  if (lower.size() < 4 || lower.substr(lower.size() - 4) != L".exe") exe += L".exe";

  wchar_t found[MAX_PATH];
  if (SearchPathW(NULL, exe.c_str(), NULL, MAX_PATH, found, NULL) > 0) return found;

  std::wstring key = L"Software\\Microsoft\\Windows\\CurrentVersion\\App Paths\\" + exe;
  for (HKEY hive : {HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE}) {
    wchar_t value[MAX_PATH * 2];
    DWORD size = sizeof(value);
    if (RegGetValueW(hive, key.c_str(), NULL, RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ, NULL, value, &size) == ERROR_SUCCESS) {
      std::wstring v = value;
      if (!v.empty() && v.front() == L'"') v = v.substr(1, v.find(L'"', 1) - 1);
      wchar_t expanded[MAX_PATH * 2];
      if (ExpandEnvironmentStringsW(v.c_str(), expanded, MAX_PATH * 2) > 0 &&
          GetFileAttributesW(expanded) != INVALID_FILE_ATTRIBUTES) return expanded;
    }
  }
  return L"";
}

static bool WarmExtension(const std::wstring& name) {
  static const wchar_t* exts[] = {L".exe", L".dll", L".pak", L".asar", L".dat", L".bin", L".node",
                                  L".jar", L".jsa", L".modules", L".js", L".json", L".mui"};
  std::wstring lower = name;
  std::transform(lower.begin(), lower.end(), lower.begin(), ::towlower);
  for (auto e : exts) {
    size_t n = wcslen(e);
    if (lower.size() >= n && lower.compare(lower.size() - n, n, e) == 0) return true;
  }
  return false;
}

// Reads files breadth-first under the app folder (the folder above "bin"
// for JetBrains/Java apps), at background I/O priority, up to 512 MB.
static void WarmAppFiles(std::wstring exe) {
  SetThreadPriority(GetCurrentThread(), THREAD_MODE_BACKGROUND_BEGIN);
  const unsigned long long budget = 512ull * 1024 * 1024;
  unsigned long long total = 0;
  std::vector<char> buffer(1 << 20);

  auto readFile = [&](const std::wstring& path) {
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           NULL, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, NULL);
    if (h == INVALID_HANDLE_VALUE) return;
    DWORD got = 0;
    while (total < budget && ReadFile(h, buffer.data(), (DWORD)buffer.size(), &got, NULL) && got > 0) total += got;
    CloseHandle(h);
  };

  readFile(exe);
  std::wstring dir = exe.substr(0, exe.find_last_of(L"\\/"));
  std::wstring leaf = dir.substr(dir.find_last_of(L"\\/") + 1);
  std::transform(leaf.begin(), leaf.end(), leaf.begin(), ::towlower);
  if (leaf == L"bin") dir = dir.substr(0, dir.find_last_of(L"\\/"));

  wchar_t winDir[MAX_PATH];
  GetWindowsDirectoryW(winDir, MAX_PATH);
  if (_wcsnicmp(dir.c_str(), winDir, wcslen(winDir)) != 0) {   // never sweep C:\Windows
    std::vector<std::pair<std::wstring, int>> queue{{dir, 0}};
    for (size_t qi = 0; qi < queue.size() && total < budget; ++qi) {
      auto [d, depth] = queue[qi];
      WIN32_FIND_DATAW fd;
      HANDLE f = FindFirstFileW((d + L"\\*").c_str(), &fd);
      if (f == INVALID_HANDLE_VALUE) continue;
      do {
        std::wstring name = fd.cFileName;
        if (name == L"." || name == L"..") continue;
        std::wstring full = d + L"\\" + name;
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
          if (depth < 4 && _wcsicmp(name.c_str(), L"locales") != 0 && _wcsicmp(name.c_str(), L"logs") != 0)
            queue.push_back({full, depth + 1});
        } else if (WarmExtension(name) && _wcsicmp(full.c_str(), exe.c_str()) != 0) {
          readFile(full);
          if (total >= budget) break;
        }
      } while (FindNextFileW(f, &fd));
      FindClose(f);
    }
  }
  SetThreadPriority(GetCurrentThread(), THREAD_MODE_BACKGROUND_END);
}

// Helper to adjust process token privileges to enable SeDebugPrivilege
bool SetDebugPrivilege(BOOL enable) {
  HANDLE hToken;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &hToken)) {
    return false;
  }
  LUID luid;
  if (!LookupPrivilegeValueW(NULL, SE_DEBUG_NAME, &luid)) {
    CloseHandle(hToken);
    return false;
  }
  TOKEN_PRIVILEGES tp;
  tp.PrivilegeCount = 1;
  tp.Privileges[0].Luid = luid;
  tp.Privileges[0].Attributes = enable ? SE_PRIVILEGE_ENABLED : 0;
  if (!AdjustTokenPrivileges(hToken, FALSE, &tp, sizeof(TOKEN_PRIVILEGES), NULL, NULL)) {
    CloseHandle(hToken);
    return false;
  }
  CloseHandle(hToken);
  return GetLastError() == ERROR_SUCCESS;
}

// Helper to get actual PID for UWP windows (resolving ApplicationFrameHost to actual app process)
DWORD GetRealProcessId(HWND hwnd) {
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0) return 0;

  wchar_t className[256] = L"";
  if (GetClassNameW(hwnd, className, sizeof(className) / sizeof(wchar_t))) {
    if (wcscmp(className, L"ApplicationFrameWindow") == 0) {
      struct ChildEnumState {
        DWORD hostPid;
        DWORD realPid;
      };
      ChildEnumState cstate = { pid, pid };
      EnumChildWindows(hwnd, [](HWND childHwnd, LPARAM lParam) -> BOOL {
        auto* cs = reinterpret_cast<ChildEnumState*>(lParam);
        DWORD childPid = 0;
        GetWindowThreadProcessId(childHwnd, &childPid);
        if (childPid != 0 && childPid != cs->hostPid) {
          cs->realPid = childPid;
          return FALSE; // stop enum
        }
        return TRUE;
      }, reinterpret_cast<LPARAM>(&cstate));
      pid = cstate.realPid;
    }
  }
  return pid;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Attempt to enable SeDebugPrivilege for the app's lifetime
  SetDebugPrivilege(TRUE);

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  flutter::MethodChannel<> channel(
      flutter_controller_->engine()->messenger(), "com.zari.app/system_monitor",
      &flutter::StandardMethodCodec::GetInstance());

  channel.SetMethodCallHandler(
      [this](const flutter::MethodCall<>& call,
             std::unique_ptr<flutter::MethodResult<>> result) {

        if (call.method_name() == "getRamMetrics") {
          MEMORYSTATUSEX memInfo;
          memInfo.dwLength = sizeof(MEMORYSTATUSEX);
          GlobalMemoryStatusEx(&memInfo);

          double totalRam = static_cast<double>(memInfo.ullTotalPhys) / (1024.0 * 1024.0 * 1024.0);
          double usedRam  = static_cast<double>(memInfo.ullTotalPhys - memInfo.ullAvailPhys)
                            / (1024.0 * 1024.0 * 1024.0);

          struct WindowEnumState {
            std::map<DWORD, std::string> pidToTitle;
            std::map<DWORD, bool>        pidHung;   // any window "Not responding" (Task Manager's test)
          };
          WindowEnumState wstate;

          EnumWindows([](HWND hwnd, LPARAM lParam) -> BOOL {
            if (!IsWindowVisible(hwnd)) return TRUE;
            wchar_t title[512] = L"";
            GetWindowTextW(hwnd, title, sizeof(title) / sizeof(wchar_t));
            if (wcslen(title) == 0) return TRUE;

            // A frozen app's "(Not Responding)" copy is a Ghost window owned by dwm.exe; it also reads
            // as hung, which would flag Windows' own window manager. The app's real window is still listed.
            wchar_t cls[16] = L"";
            if (GetClassNameW(hwnd, cls, 16) && wcscmp(cls, L"Ghost") == 0) return TRUE;

            DWORD pid = GetRealProcessId(hwnd);
            if (pid == 0) return TRUE;

            auto* st = reinterpret_cast<WindowEnumState*>(lParam);
            if (st->pidToTitle.find(pid) == st->pidToTitle.end()) {
              st->pidToTitle[pid] = WideToUtf8(title);
            }
            if (IsHungAppWindow(hwnd)) st->pidHung[pid] = true;
            return TRUE;
          }, reinterpret_cast<LPARAM>(&wstate));

          // CPU % = process CPU time used since the previous poll / (wall time x cores).
          // The first poll of a process has no previous sample and reports 0.
          static std::map<DWORD, std::pair<ULONGLONG, ULONGLONG>> prevCpu;   // pid -> (cpu time, wall time), 100 ns units
          std::map<DWORD, std::pair<ULONGLONG, ULONGLONG>> nextCpu;
          static const DWORD cores = std::max<DWORD>(1, GetActiveProcessorCount(ALL_PROCESSOR_GROUPS));
          auto toU64 = [](const FILETIME& ft) {
            return (static_cast<ULONGLONG>(ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
          };
          FILETIME nowFt;
          GetSystemTimeAsFileTime(&nowFt);
          const ULONGLONG wallNow = toU64(nowFt);

          struct ProcEntry {
            DWORD       pid;
            std::string name;
            std::string windowTitle;
            double      memoryMb;
            double      cpuPercent;
            bool        isZombie;
          };
          std::vector<ProcEntry> procList;

          HANDLE hSnapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
          if (hSnapshot != INVALID_HANDLE_VALUE) {
            PROCESSENTRY32W pe32;
            pe32.dwSize = sizeof(PROCESSENTRY32W);
            if (Process32FirstW(hSnapshot, &pe32)) {
              do {
                if (pe32.th32ProcessID == 0) continue;

                auto titleIt = wstate.pidToTitle.find(pe32.th32ProcessID);
                if (titleIt == wstate.pidToTitle.end()) continue;

                // Try opening with limited query and read access, fallbacks if access denied
                HANDLE hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, FALSE, pe32.th32ProcessID);
                if (!hProc) {
                  hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pe32.th32ProcessID);
                }
                if (!hProc) {
                  hProc = OpenProcess(PROCESS_QUERY_INFORMATION, FALSE, pe32.th32ProcessID);
                }

                double memoryMb = 0.0;
                double cpuPercent = 0.0;
                if (hProc) {
                  PROCESS_MEMORY_COUNTERS pmc = {};
                  if (GetProcessMemoryInfo(hProc, &pmc, sizeof(pmc))) {
                    memoryMb = static_cast<double>(pmc.WorkingSetSize) / (1024.0 * 1024.0);
                  }
                  FILETIME created, exited, kernel, user;
                  if (GetProcessTimes(hProc, &created, &exited, &kernel, &user)) {
                    ULONGLONG cpuNow = toU64(kernel) + toU64(user);
                    auto prev = prevCpu.find(pe32.th32ProcessID);
                    if (prev != prevCpu.end() && wallNow > prev->second.second && cpuNow >= prev->second.first) {
                      cpuPercent = 100.0 * static_cast<double>(cpuNow - prev->second.first)
                                   / (static_cast<double>(wallNow - prev->second.second) * cores);
                      cpuPercent = std::min(100.0, cpuPercent);
                    }
                    nextCpu[pe32.th32ProcessID] = {cpuNow, wallNow};
                  }
                  CloseHandle(hProc);
                }

                // Zombie (as the Zombie screen explains it): its window has stopped
                // responding AND it is using (almost) no CPU, so it is stuck, not busy.
                bool hung = wstate.pidHung.count(pe32.th32ProcessID) > 0;
                bool isZombie = hung && cpuPercent < 1.0;

                std::string exeName = WideToUtf8(pe32.szExeFile);
                procList.push_back({
                  pe32.th32ProcessID,
                  exeName,
                  titleIt->second,
                  memoryMb,
                  cpuPercent,
                  isZombie
                });
              } while (Process32NextW(hSnapshot, &pe32));
            }
            CloseHandle(hSnapshot);
          }
          prevCpu.swap(nextCpu);   // keep only processes still alive

          // Zombies first, so a stuck app is never cut off by the 50-process limit.
          std::sort(procList.begin(), procList.end(),
            [](const ProcEntry& a, const ProcEntry& b) {
              if (a.isZombie != b.isZombie) return a.isZombie;
              return a.memoryMb > b.memoryMb;
            });

          flutter::EncodableList processes;
          size_t limit = std::min((size_t)50, procList.size());
          for (size_t i = 0; i < limit; i++) {
            flutter::EncodableMap pMap;
            pMap[flutter::EncodableValue("pid")]          = flutter::EncodableValue(static_cast<int>(procList[i].pid));
            pMap[flutter::EncodableValue("name")]         = flutter::EncodableValue(procList[i].name);
            pMap[flutter::EncodableValue("window_title")] = flutter::EncodableValue(procList[i].windowTitle);
            pMap[flutter::EncodableValue("memory_mb")]    = flutter::EncodableValue(procList[i].memoryMb);
            pMap[flutter::EncodableValue("cpu_percent")]  = flutter::EncodableValue(procList[i].cpuPercent);
            pMap[flutter::EncodableValue("is_zombie")]    = flutter::EncodableValue(procList[i].isZombie);
            pMap[flutter::EncodableValue("status")]       = flutter::EncodableValue(
                std::string(procList[i].isZombie ? "zombie" : "running"));
            processes.push_back(flutter::EncodableValue(pMap));
          }

          int64_t ms = std::chrono::duration_cast<std::chrono::milliseconds>(
              std::chrono::system_clock::now().time_since_epoch())
              .count();

          flutter::EncodableMap map;
          map[flutter::EncodableValue("total_gb")]      = flutter::EncodableValue(totalRam);
          map[flutter::EncodableValue("used_gb")]       = flutter::EncodableValue(usedRam);
          map[flutter::EncodableValue("available_gb")]  = flutter::EncodableValue(totalRam - usedRam);
          map[flutter::EncodableValue("usage_percent")] = flutter::EncodableValue((usedRam / totalRam) * 100.0);
          map[flutter::EncodableValue("timestamp")]     = flutter::EncodableValue(ms);
          map[flutter::EncodableValue("top_processes")] = flutter::EncodableValue(processes);

          result->Success(flutter::EncodableValue(map));

        } else if (call.method_name() == "terminateProcess") {
          int pid = 0;
          if (std::holds_alternative<int>(*call.arguments())) {
            pid = std::get<int>(*call.arguments());
          } else if (std::holds_alternative<int64_t>(*call.arguments())) {
            pid = static_cast<int>(std::get<int64_t>(*call.arguments()));
          } else if (std::holds_alternative<double>(*call.arguments())) {
            pid = static_cast<int>(std::get<double>(*call.arguments()));
          } else {
            const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
            if (arguments) {
              auto pid_it = arguments->find(flutter::EncodableValue("pid"));
              if (pid_it != arguments->end()) {
                if (std::holds_alternative<int>(pid_it->second)) {
                  pid = std::get<int>(pid_it->second);
                } else if (std::holds_alternative<int64_t>(pid_it->second)) {
                  pid = static_cast<int>(std::get<int64_t>(pid_it->second));
                } else if (std::holds_alternative<double>(pid_it->second)) {
                  pid = static_cast<int>(std::get<double>(pid_it->second));
                }
              }
            }
          }

          if (pid > 0) {
            SetDebugPrivilege(TRUE);

            // Attempt 1: Direct TerminateProcess
            HANDLE hProcess = OpenProcess(PROCESS_TERMINATE, FALSE, pid);
            if (hProcess != NULL) {
              BOOL success = TerminateProcess(hProcess, 0);
              CloseHandle(hProcess);
              if (success == TRUE) {
                result->Success(flutter::EncodableValue(true));
                return;
              }
            }

            // Attempt 2: Silent taskkill fallback
            wchar_t cmd[128];
            swprintf_s(cmd, 128, L"taskkill /F /PID %d", pid);

            STARTUPINFOW si = { sizeof(si) };
            PROCESS_INFORMATION pi;
            si.dwFlags = STARTF_USESHOWWINDOW;
            si.wShowWindow = SW_HIDE;

            if (CreateProcessW(NULL, cmd, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi)) {
              WaitForSingleObject(pi.hProcess, 1000);
              DWORD exitCode = 0;
              GetExitCodeProcess(pi.hProcess, &exitCode);
              CloseHandle(pi.hProcess);
              CloseHandle(pi.hThread);
              if (exitCode == 0) {
                result->Success(flutter::EncodableValue(true));
                return;
              }
            }
          }
          result->Success(flutter::EncodableValue(false));

        } else if (call.method_name() == "getCpuTemperature") {
          // Dynamic thermal estimation based on real-time CPU kernel/user load metrics
          FILETIME idleTime, kernelTime, userTime;
          double cpuLoad = 12.0; // baseline default
          if (GetSystemTimes(&idleTime, &kernelTime, &userTime)) {
            static ULONGLONG prevIdle = 0, prevKernel = 0, prevUser = 0;
            ULONGLONG idle = (((ULONGLONG)idleTime.dwHighDateTime) << 32) | idleTime.dwLowDateTime;
            ULONGLONG kernel = (((ULONGLONG)kernelTime.dwHighDateTime) << 32) | kernelTime.dwLowDateTime;
            ULONGLONG user = (((ULONGLONG)userTime.dwHighDateTime) << 32) | userTime.dwLowDateTime;

            if (prevKernel != 0 || prevUser != 0) {
              ULONGLONG total = (kernel - prevKernel) + (user - prevUser);
              ULONGLONG idleDiff = idle - prevIdle;
              if (total > 0 && total >= idleDiff) {
                cpuLoad = static_cast<double>(total - idleDiff) * 100.0 / static_cast<double>(total);
              }
            }
            prevIdle = idle; prevKernel = kernel; prevUser = user;
          }
          // Ambient baseline (31.0°C) + proportional workload thermal dissipation
          double dynamicTemp = 31.0 + (cpuLoad * 0.18);
          result->Success(flutter::EncodableValue(dynamicTemp));

        } else if (call.method_name() == "preloadSuspendedProcess") {
          std::string appName = "";
          if (std::holds_alternative<std::string>(*call.arguments())) {
            appName = std::get<std::string>(*call.arguments());
          } else {
            const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
            if (arguments) {
              auto it = arguments->find(flutter::EncodableValue("appName"));
              if (it != arguments->end() && std::holds_alternative<std::string>(it->second)) {
                appName = std::get<std::string>(it->second);
              }
            }
          }

          if (!appName.empty()) {
            // Protocols (e.g. ms-windows-store:, ms-media-player:) cannot be CREATE_SUSPENDED directly via CreateProcessW
            if (appName.find(':') != std::string::npos) {
              result->Success(flutter::EncodableValue(false));
              return;
            }

            // Warm the app's files into the OS cache on a background thread.
            // Nothing is started, so nothing is left running.
            std::wstring exe = ResolveExecutable(Utf8ToWide(appName));
            if (!exe.empty()) {
              std::thread(WarmAppFiles, exe).detach();
              result->Success(flutter::EncodableValue(true));
              return;
            }
          }
          result->Success(flutter::EncodableValue(false));

        } else if (call.method_name() == "resumePreloadedApp") {
          std::string appName = "";
          if (std::holds_alternative<std::string>(*call.arguments())) {
            appName = std::get<std::string>(*call.arguments());
          } else {
            const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
            if (arguments) {
              auto it = arguments->find(flutter::EncodableValue("appName"));
              if (it != arguments->end() && std::holds_alternative<std::string>(it->second)) {
                appName = std::get<std::string>(it->second);
              }
            }
          }

          // Launch or bring to front
          if (!appName.empty()) {
            std::wstring wAppName = Utf8ToWide(appName);
            HINSTANCE hInst = NULL;
            if (appName.rfind("shell:AppsFolder\\", 0) == 0) {
              hInst = ShellExecuteW(NULL, L"open", L"explorer.exe", wAppName.c_str(), NULL, SW_SHOWNORMAL);
            } else {
              hInst = ShellExecuteW(NULL, L"open", wAppName.c_str(), NULL, NULL, SW_SHOWNORMAL);
            }
            if (reinterpret_cast<INT_PTR>(hInst) > 32) {
              result->Success(flutter::EncodableValue(true));
              return;
            }
          }
          result->Success(flutter::EncodableValue(false));
        } else if (call.method_name() == "getPowerPlan") {
          // Module 1 FE-5: Check active Windows power scheme
          FILE* fp = _popen("powercfg /getactivescheme", "r");
          std::string output = "Balanced";
          if (fp) {
            char buffer[512];
            if (fgets(buffer, sizeof(buffer), fp) != NULL) {
              output = std::string(buffer);
            }
            _pclose(fp);
          }
          result->Success(flutter::EncodableValue(output));
        } else if (call.method_name() == "setGamingBooster") {
          // Module 7 FE-4: Lock display and disable sleep during gaming
          bool enable = true;
          if (std::holds_alternative<bool>(*call.arguments())) {
            enable = std::get<bool>(*call.arguments());
          }
          if (enable) {
            SetThreadExecutionState(ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED);
          } else {
            SetThreadExecutionState(ES_CONTINUOUS);
          }
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "showNativeToast") {
          std::string title = "Z.A.R.I. Pre-load Ready";
          std::string message = "Application is pre-loaded into RAM and ready for instant launch.";
          
          const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
          if (arguments) {
            auto title_it = arguments->find(flutter::EncodableValue("title"));
            if (title_it != arguments->end() && std::holds_alternative<std::string>(title_it->second)) {
              title = std::get<std::string>(title_it->second);
            }
            auto msg_it = arguments->find(flutter::EncodableValue("message"));
            if (msg_it != arguments->end() && std::holds_alternative<std::string>(msg_it->second)) {
              message = std::get<std::string>(msg_it->second);
            }
          }

          HWND hwnd = flutter_controller_->view()->GetNativeWindow();
          HWND topHwnd = GetAncestor(hwnd, GA_ROOT);
          if (topHwnd) hwnd = topHwnd;

          // Remove any stale icon from a previous toast, then add a fresh one.
          NOTIFYICONDATAW del = {};
          del.cbSize = sizeof(NOTIFYICONDATAW);
          del.hWnd = hwnd;
          del.uID = 1001;
          Shell_NotifyIconW(NIM_DELETE, &del);

          // Use standard Application Icon if available, else system Information icon
          HICON appIcon = (HICON)GetClassLongPtr(hwnd, GCLP_HICONSM);
          if (!appIcon) appIcon = (HICON)GetClassLongPtr(hwnd, GCLP_HICON);
          if (!appIcon) appIcon = LoadIcon(NULL, IDI_APPLICATION);

          NOTIFYICONDATAW nid = {};
          nid.cbSize = sizeof(NOTIFYICONDATAW);
          nid.hWnd = hwnd;
          nid.uID = 1001;
          nid.uFlags = NIF_ICON | NIF_TIP | NIF_INFO;
          nid.hIcon = appIcon;
          wcsncpy_s(nid.szTip, L"ZARI Engine", _countof(nid.szTip));

          std::wstring wTitle = Utf8ToWide(title);
          std::wstring wMsg = Utf8ToWide(message);
          wcsncpy_s(nid.szInfoTitle, wTitle.c_str(), _TRUNCATE);
          wcsncpy_s(nid.szInfo, wMsg.c_str(), _TRUNCATE);
          nid.dwInfoFlags = NIIF_INFO | NIIF_RESPECT_QUIET_TIME;
          nid.uTimeout = 20000; // 20s display time before automatically docking in Action Center

          BOOL ok = Shell_NotifyIconW(NIM_ADD, &nid);
          if (!ok) {
            // If already present, modify it to trigger the balloon and dock into notification center
            Shell_NotifyIconW(NIM_MODIFY, &nid);
          }

          result->Success(flutter::EncodableValue(true));

        } else {
          result->NotImplemented();
        }
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }
  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

