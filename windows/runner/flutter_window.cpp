#include "flutter_window.h"

#include <optional>
#include <windows.h>
#include <shellapi.h>
#include <psapi.h>
#include <tlhelp32.h>
#include <chrono>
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
          };
          WindowEnumState wstate;

          EnumWindows([](HWND hwnd, LPARAM lParam) -> BOOL {
            if (!IsWindowVisible(hwnd)) return TRUE;
            wchar_t title[512] = L"";
            GetWindowTextW(hwnd, title, sizeof(title) / sizeof(wchar_t));
            if (wcslen(title) == 0) return TRUE;

            DWORD pid = GetRealProcessId(hwnd);
            if (pid == 0) return TRUE;

            auto* st = reinterpret_cast<WindowEnumState*>(lParam);
            if (st->pidToTitle.find(pid) == st->pidToTitle.end()) {
              st->pidToTitle[pid] = WideToUtf8(title);
            }
            return TRUE;
          }, reinterpret_cast<LPARAM>(&wstate));

          struct ProcEntry {
            DWORD       pid;
            std::string name;
            std::string windowTitle;
            double      memoryMb;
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
                if (hProc) {
                  PROCESS_MEMORY_COUNTERS pmc = {};
                  if (GetProcessMemoryInfo(hProc, &pmc, sizeof(pmc))) {
                    memoryMb = static_cast<double>(pmc.WorkingSetSize) / (1024.0 * 1024.0);
                  }
                  CloseHandle(hProc);
                }

                std::string exeName = WideToUtf8(pe32.szExeFile);
                procList.push_back({
                  pe32.th32ProcessID,
                  exeName,
                  titleIt->second,
                  memoryMb
                });
              } while (Process32NextW(hSnapshot, &pe32));
            }
            CloseHandle(hSnapshot);
          }

          std::sort(procList.begin(), procList.end(),
            [](const ProcEntry& a, const ProcEntry& b) {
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
            pMap[flutter::EncodableValue("cpu_percent")]  = flutter::EncodableValue(0.0);
            pMap[flutter::EncodableValue("is_zombie")]    = flutter::EncodableValue(false);
            pMap[flutter::EncodableValue("status")]       = flutter::EncodableValue(std::string("running"));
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
          result->Success(flutter::EncodableValue(45.0));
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
            std::wstring wAppName = Utf8ToWide(appName);
            if (wAppName.find(L".exe") == std::wstring::npos) {
              wAppName += L".exe";
            }

            STARTUPINFOW si = { sizeof(si) };
            PROCESS_INFORMATION pi = { 0 };
            si.dwFlags = STARTF_USESHOWWINDOW;
            si.wShowWindow = SW_HIDE;

            // CREATE_SUSPENDED (0x00000004) + CREATE_NO_WINDOW (0x08000000)
            BOOL success = CreateProcessW(
                NULL,
                &wAppName[0],
                NULL,
                NULL,
                FALSE,
                CREATE_SUSPENDED | CREATE_NO_WINDOW,
                NULL,
                NULL,
                &si,
                &pi);

            if (success) {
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
          NOTIFYICONDATAW nid = {};
          nid.cbSize = sizeof(NOTIFYICONDATAW);
          nid.hWnd = hwnd;
          nid.uID = 1001;
          nid.uFlags = NIF_INFO | NIF_TIP | NIF_ICON;
          nid.hIcon = LoadIcon(NULL, IDI_INFORMATION);
          wcsncpy_s(nid.szTip, L"ZARI - Zero Latency AI", _countof(nid.szTip));
          std::wstring wTitle = Utf8ToWide(title);
          std::wstring wMsg = Utf8ToWide(message);
          wcsncpy_s(nid.szInfoTitle, wTitle.c_str(), _countof(nid.szInfoTitle));
          wcsncpy_s(nid.szInfo, wMsg.c_str(), _countof(nid.szInfo));
          nid.dwInfoFlags = NIIF_INFO | NIIF_LARGE_ICON;

          Shell_NotifyIconW(NIM_ADD, &nid);
          Shell_NotifyIconW(NIM_MODIFY, &nid);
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

