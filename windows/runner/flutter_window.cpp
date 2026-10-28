#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.Collections.h>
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
        const auto& method = call.method_name();
        if (method != "cancelTransfer" && method != "showTransfer" &&
            method != "updateTransfer") {
          result->NotImplemented();
          return;
        }
        const auto* arguments =
            call.arguments()
                ? std::get_if<flutter::EncodableMap>(call.arguments())
                : nullptr;
        if (!arguments) {
          result->Error("invalid_arguments", "Expected transfer arguments.");
          return;
        }
        const auto id = arguments->find(flutter::EncodableValue("id"));
        const auto app_id =
            arguments->find(flutter::EncodableValue("appUserModelId"));
        const auto group = arguments->find(flutter::EncodableValue("group"));
        if (id == arguments->end() || app_id == arguments->end() ||
            group == arguments->end()) {
          result->Error("invalid_arguments", "Missing transfer identity.");
          return;
        }
        const auto* notification_id = std::get_if<int32_t>(&id->second);
        const auto* app_user_model_id = std::get_if<std::string>(&app_id->second);
        const auto* notification_group = std::get_if<std::string>(&group->second);
        if (!notification_id || *notification_id < -0x7fffffff ||
            *notification_id > -0x40000000 ||
            !app_user_model_id || app_user_model_id->empty() ||
            !notification_group || notification_group->empty()) {
          result->Error("invalid_arguments", "Invalid transfer identity.");
          return;
        }
        try {
          using namespace winrt::Windows::UI::Notifications;
          const auto tag = winrt::to_hstring(*notification_id);
          const auto toast_group = winrt::to_hstring(*notification_group);
          const auto aumid = winrt::to_hstring(*app_user_model_id);
          if (method == "cancelTransfer") {
            ToastNotificationManager::History().Remove(tag, toast_group, aumid);
            result->Success();
            return;
          }
          const auto bindings =
              arguments->find(flutter::EncodableValue("bindings"));
          const auto* values =
              bindings == arguments->end()
                  ? nullptr
                  : std::get_if<flutter::EncodableMap>(&bindings->second);
          if (!values) {
            result->Error("invalid_arguments", "Missing transfer bindings.");
            return;
          }
          NotificationData data;
          data.SequenceNumber(0);
          for (const auto& pair : *values) {
            const auto* key = std::get_if<std::string>(&pair.first);
            const auto* value = std::get_if<std::string>(&pair.second);
            if (!key || !value) {
              result->Error("invalid_arguments", "Invalid transfer bindings.");
              return;
            }
            data.Values().Insert(winrt::to_hstring(*key),
                                 winrt::to_hstring(*value));
          }
          const auto notifier =
              ToastNotificationManager::CreateToastNotifier(aumid);
          if (method == "updateTransfer") {
            const auto updated = notifier.Update(data, tag, toast_group);
            result->Success(flutter::EncodableValue(
                updated == NotificationUpdateResult::Succeeded));
            return;
          }
          const auto xml = arguments->find(flutter::EncodableValue("xml"));
          const auto* content = xml == arguments->end()
                                    ? nullptr
                                    : std::get_if<std::string>(&xml->second);
          if (!content) {
            result->Error("invalid_arguments", "Missing transfer content.");
            return;
          }
          winrt::Windows::Data::Xml::Dom::XmlDocument document;
          document.LoadXml(winrt::to_hstring(*content));
          ToastNotification notification(document);
          notification.Tag(tag);
          notification.Group(toast_group);
          notification.Data(data);
          notifier.Show(notification);
          result->Success();
        } catch (const winrt::hresult_error&) {
          result->Error("notification_transfer_failed",
                        "Windows could not process the transfer notification.");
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
