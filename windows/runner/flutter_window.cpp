#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.UI.Notifications.h>

#include <optional>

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
  notification_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "im.axi.axichat/notifications",
          &flutter::StandardMethodCodec::GetInstance());
  notification_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != "cancelTransfer") {
          result->NotImplemented();
          return;
        }
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (!arguments) {
          result->Error("invalid_arguments", "Expected transfer arguments.");
          return;
        }
        const auto id = arguments->find(flutter::EncodableValue("id"));
        const auto app_id =
            arguments->find(flutter::EncodableValue("appUserModelId"));
        if (id == arguments->end() || app_id == arguments->end()) {
          result->Error("invalid_arguments", "Missing transfer identity.");
          return;
        }
        const auto* notification_id = std::get_if<int32_t>(&id->second);
        const auto* app_user_model_id = std::get_if<std::string>(&app_id->second);
        if (!notification_id || *notification_id < -0x7fffffff ||
            *notification_id > -0x40000000 ||
            !app_user_model_id || app_user_model_id->empty()) {
          result->Error("invalid_arguments", "Invalid transfer identity.");
          return;
        }
        try {
          winrt::Windows::UI::Notifications::ToastNotificationManager::History()
              .Remove(winrt::to_hstring(*notification_id), L"",
                      winrt::to_hstring(*app_user_model_id));
          result->Success();
        } catch (const winrt::hresult_error&) {
          result->Error("notification_cancel_failed",
                        "Windows could not remove the transfer notification.");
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
  if (notification_channel_) {
    notification_channel_->SetMethodCallHandler(nullptr);
    notification_channel_ = nullptr;
  }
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
