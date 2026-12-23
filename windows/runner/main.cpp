#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Harden DLL search order to avoid loading from unsafe directories.
  const DWORD dll_search_flags = LOAD_LIBRARY_SEARCH_DEFAULT_DIRS;
  const wchar_t *empty_search_path = L"";
  if (!::SetDefaultDllDirectories(dll_search_flags)) {
    ::SetDllDirectoryW(empty_search_path);
  }

  std::vector<wchar_t> executable_path(32768);
  const DWORD length = ::GetModuleFileNameW(
      nullptr, executable_path.data(), static_cast<DWORD>(executable_path.size()));
  if (length == 0 || length >= executable_path.size()) {
    ::MessageBoxW(nullptr, L"Could not locate the Axichat executable.",
                  L"Axichat", MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }
  const std::wstring executable(executable_path.data(), length);
  const auto separator = executable.find_last_of(L"\\/");
  if (separator == std::wstring::npos ||
      !::LoadLibraryExW((executable.substr(0, separator + 1) + L"sqlcipher.dll").c_str(),
                        nullptr, LOAD_LIBRARY_SEARCH_DEFAULT_DIRS |
                                     LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR)) {
    ::MessageBoxW(nullptr, L"Could not load the bundled SQLCipher library.",
                  L"Axichat", MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

#if !defined(NDEBUG)
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
#else
  // Drop external args in release builds to reduce untrusted input.
  std::vector<std::string> command_line_arguments;
#endif

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1360, 760);
  if (!window.Create(L"axichat", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
