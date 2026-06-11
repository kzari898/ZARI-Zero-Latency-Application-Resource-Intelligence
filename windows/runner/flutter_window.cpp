#include "flutter_window.h"

#include <optional>
#include <windows.h>
#include <psapi.h>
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

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  // ZARI System Monitor Method Channel (C++ Backend implementation)
  flutter::MethodChannel<> channel(
      flutter_controller_->engine()->messenger(), "com.zari.app/system_monitor",
      &flutter::StandardMethodCodec::GetInstance());

  channel.SetMethodCallHandler(
      [](const flutter::MethodCall<>& call,
         std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() == "getRamMetrics") {
          MEMORYSTATUSEX memInfo;
          memInfo.dwLength = sizeof(MEMORYSTATUSEX);
          GlobalMemoryStatusEx(&memInfo);

          double totalRam = static_cast<double>(memInfo.ullTotalPhys) / (1024.0 * 1024.0 * 1024.0);
          double usedRam = static_cast<double>(memInfo.ullTotalPhys - memInfo.ullAvailPhys) / (1024.0 * 1024.0 * 1024.0);

          flutter::EncodableList processes;

          DWORD aProcesses[1024], cbNeeded, cProcesses;
          if (EnumProcesses(aProcesses, sizeof(aProcesses), &cbNeeded)) {
            cProcesses = cbNeeded / sizeof(DWORD);

            struct ProcInfo {
              DWORD pid;
              std::string name;
              double memory;
            };
            std::vector<ProcInfo> procList;

            for (unsigned int i = 0; i < cProcesses; i++) {
              if (aProcesses[i] != 0) {
                HANDLE hProcess = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, FALSE, aProcesses[i]);
                if (hProcess != NULL) {
                  PROCESS_MEMORY_COUNTERS pmc;
                  if (GetProcessMemoryInfo(hProcess, &pmc, sizeof(pmc))) {
                    char szProcessName[MAX_PATH] = "<unknown>";
                    HMODULE hMod;
                    DWORD cbNeededMod;
                    if (EnumProcessModules(hProcess, &hMod, sizeof(hMod), &cbNeededMod)) {
                      GetModuleBaseNameA(hProcess, hMod, szProcessName, sizeof(szProcessName)/sizeof(char));
                    }
                    procList.push_back({aProcesses[i], std::string(szProcessName), static_cast<double>(pmc.WorkingSetSize) / (1024.0 * 1024.0)});
                  }
                  CloseHandle(hProcess);
                }
              }
            }

            std::sort(procList.begin(), procList.end(), [](const ProcInfo& a, const ProcInfo& b) {
              return a.memory > b.memory;
            });

            for (size_t i = 0; i < std::min((size_t)5, procList.size()); i++) {
              flutter::EncodableMap pMap;
              pMap[flutter::EncodableValue("pid")] = flutter::EncodableValue(static_cast<int>(procList[i].pid));
              pMap[flutter::EncodableValue("name")] = flutter::EncodableValue(procList[i].name);
              pMap[flutter::EncodableValue("memory_mb")] = flutter::EncodableValue(procList[i].memory);
              pMap[flutter::EncodableValue("cpu_percent")] = flutter::EncodableValue(0.0);
              pMap[flutter::EncodableValue("is_zombie")] = flutter::EncodableValue(false);
              pMap[flutter::EncodableValue("status")] = flutter::EncodableValue("running");
              processes.push_back(flutter::EncodableValue(pMap));
            }
          }

          flutter::EncodableMap map;
          map[flutter::EncodableValue("total_gb")] = flutter::EncodableValue(totalRam);
          map[flutter::EncodableValue("used_gb")] = flutter::EncodableValue(usedRam);
          map[flutter::EncodableValue("available_gb")] = flutter::EncodableValue(totalRam - usedRam);
          map[flutter::EncodableValue("usage_percent")] = flutter::EncodableValue((usedRam / totalRam) * 100.0);
          map[flutter::EncodableValue("timestamp")] = flutter::EncodableValue(static_cast<int>(GetTickCount64()));
          map[flutter::EncodableValue("top_processes")] = flutter::EncodableValue(processes);

          result->Success(flutter::EncodableValue(map));
        } else if (call.method_name() == "getCpuTemperature") {
          result->Success(flutter::EncodableValue(45.0)); // Mocked temp for UI safety bounds
        } else {
          result->NotImplemented();
        }
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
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
  // Give Flutter, including plugins, an opportunity to handle window messages.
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
