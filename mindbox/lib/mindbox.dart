import 'package:flutter/foundation.dart';
import 'package:mindbox_android/mindbox_android.dart';
import 'package:mindbox_ios/mindbox_ios.dart';
import 'package:mindbox_platform_interface/mindbox_platform_interface.dart';
import 'src/advertising_identifier_gate.dart';
export 'package:mindbox_platform_interface/mindbox_platform_interface.dart'
    show
        Configuration,
        MindboxError,
        MindboxProtocolError,
        MindboxNetworkError,
        MindboxInternalError,
        MindboxValidationError,
        MindboxServerError,
        LogLevel,
        InAppCallback,
        UrlInAppCallback,
        EmptyInAppCallback,
        CopyPayloadInAppCallback,
        CustomInAppCallback,
        InAppClickHandler,
        InAppDismissedHandler,
        TicketProvider,
        TicketRequest;
export 'src/embedded_block.dart' show MindboxEmbeddedBlock;
export 'src/embedded_block_fail_reason.dart' show MindboxEmbeddedBlockFailReason;
export 'src/embedded_block_loading_strategy.dart' show MindboxEmbeddedBlockLoadingStrategy;

/// Basic Mindbox API.
class Mindbox {
  Mindbox._();

  static Mindbox? _instance;

  final _advertisingIdentifierGate = AdvertisingIdentifierGate();

  /// The instance of the [Mindbox] to use.
  static Mindbox get instance => _getOrCreateInstance();

  static Mindbox _getOrCreateInstance() {
    if (_instance != null) {
      return _instance!;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      MindboxAndroidPlatform.registerPlatform();
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      MindboxIosPlatform.registerPlatform();
    }

    _instance = Mindbox._();
    return _instance!;
  }

  /// Returns SDK version.
  ///
  /// On error returns "Unknown" on iOS platform and empty string on Android.
  Future<String> get nativeSdkVersion async =>
      MindboxPlatform.instance.nativeSdkVersion;

  /// Initializes the SDK for further work.
  ///
  /// You can call this method multiple times to set new configuration params.
  /// Read more about [Configuration] parameter.
  ///
  /// [ticketProvider] returns an authentication ticket for personalized
  /// in-apps. A call without it keeps the current provider.
  void init(
      {required Configuration configuration, TicketProvider? ticketProvider}) {
    _advertisingIdentifierGate.init(
        disableTrackingIds: configuration.disableTrackingIds ?? false);
    MindboxPlatform.instance
        .init(configuration: configuration, ticketProvider: ticketProvider);
  }

  /// Method to obtain device UUID.
  ///
  /// Callback returns UUID when Mindbox SDK is initialized. See also [init].
  void getDeviceUUID(Function(String uuid) callback) {
    MindboxPlatform.instance.getDeviceUUID(callback: callback);
  }

  /// Method to obtain token.
  ///
  /// Callback returns token when Mindbox SDK is initialized. See also [init].
  @Deprecated('Use method getTokens')
  void getToken(Function(String token) callback) {
    MindboxPlatform.instance.getToken(callback: callback);
  }

  /// Method to obtain all push tokens as json string like
  ///  {"FCM":"token1","HMS":"token2","RuStore":"token3"}
  ///
  /// Callback returns tokens when Mindbox SDK is initialized. See also [init].
  void getTokens(Function(String token) callback) {
    MindboxPlatform.instance.getTokens(callback: callback);
  }

  /// Method for managing sdk logging
  void setLogLevel({required LogLevel logLevel}) {
    MindboxPlatform.instance.setLogLevel(logLevel: logLevel);
  }

  /// Method for handling push-notification click.
  ///
  /// Returns link from push-notification to callback.
  void onPushClickReceived(PushClickHandler handler) {
    MindboxPlatform.instance.onPushClickReceived(handler: handler);
  }

  /// Method for handling In-app click.
  ///
  /// Returns id, redirectUrl and payload from In-app to callback.
  ///
  /// Deprecated - Use [registerInAppCallbacks] method instead
  @Deprecated('Use method registerInAppCallbacks')
  void onInAppClickRecieved(InAppClickHandler handler) {
    // ignore: deprecated_member_use
    MindboxPlatform.instance.onInAppClickRecieved(handler: handler);
  }

  /// Method for handling In-app dismiss.
  ///
  /// Returns id when In-app dismiss to callback.
  ///
  /// Deprecated - Use [registerInAppCallbacks] method instead
  @Deprecated('Use method registerInAppCallbacks')
  void onInAppDismissed(InAppDismissedHandler handler) {
    // ignore: deprecated_member_use
    MindboxPlatform.instance.onInAppismissed(handler: handler);
  }

  /// Method for register a custom event.
  void executeAsyncOperation({
    required String operationSystemName,
    required Map<String, dynamic> operationBody,
  }) async {
    MindboxPlatform.instance.executeAsyncOperation(
      operationSystemName: operationSystemName,
      operationBody: operationBody,
    );
  }

  /// Method for executing an operation synchronously.
  void executeSyncOperation({
    required String operationSystemName,
    required Map<String, dynamic> operationBody,
    required Function(String response) onSuccess,
    required Function(MindboxError error) onError,
  }) async {
    MindboxPlatform.instance.executeSyncOperation(
      operationSystemName: operationSystemName,
      operationBody: operationBody,
      onSuccess: onSuccess,
      onError: onError,
    );
  }

  /// Method for handling In-app click and dismiss. Returns id, payload and url
  /// to callback.
  void registerInAppCallback({required List<InAppCallback> callbacks}) {
    MindboxPlatform.instance.registerInAppCallbacks(inAppCallbacks: callbacks);
  }

  /// This method is kept for backward compatibility. The `granted` argument is ignored.
  ///
  /// The SDK reads the current system authorization status and, if it differs
  /// from the last known value, sends an update to the backend.
  @Deprecated('Use `refreshNotificationPermissionStatus` instead')
  void updateNotificationPermissionStatus({required bool granted}) {
    MindboxPlatform.instance.refreshNotificationPermissionStatus();
  }

  /// Checks the current system authorization status for push notifications
  /// and reports any changes to Mindbox.
  ///
  /// Example usage:
  /// ```dart
  /// Mindbox.instance.refreshNotificationPermissionStatus();
  /// ```
  void refreshNotificationPermissionStatus() {
    MindboxPlatform.instance.refreshNotificationPermissionStatus();
  }

  /// Passes the app's advertising identifier (IDFA) to Mindbox. iOS only,
  /// does nothing on Android.
  ///
  /// The SDK does not read the IDFA itself: call this method at launch and on
  /// every return to the foreground. `null`, an empty string or zeros mean
  /// there is no tracking consent and clear the IDFA sent earlier.
  /// The IDFA is sent only if the app's `PrivacyInfo.xcprivacy` declares the
  /// Mindbox tracking host. A value set before [init] is held and passed on
  /// by [init] once `disableTrackingIds` is known.
  ///
  /// Example usage:
  /// ```dart
  /// Mindbox.instance.setAdvertisingIdentifier(
  ///     await AppTrackingTransparency.getAdvertisingIdentifier());
  /// ```
  void setAdvertisingIdentifier(String? identifier) {
    _advertisingIdentifierGate.setAdvertisingIdentifier(identifier);
  }

  /// Writes a log message to the native Mindbox logging system.
  ///
  /// Usage example:
  ///
  /// ```dart
  /// Mindbox.instance.writeNativeLog(
  ///   message: 'This is a debug message',
  ///   logLevel: LogLevel.debug,
  /// );
  /// ```
  ///
  /// [message]: The message to be logged.
  /// [logLevel]: The severity level of the log message [LogLevel].
  ///
  void writeNativeLog({required String message, required LogLevel logLevel}) {
    MindboxPlatform.instance
        .writeNativeLog(message: message, logLevel: logLevel);
  }
}
