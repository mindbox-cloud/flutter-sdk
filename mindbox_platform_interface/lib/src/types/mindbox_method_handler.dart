import 'dart:convert';

import 'package:flutter/services.dart';

import '../../mindbox_platform_interface.dart';

class _PendingCallbackMethod {
  _PendingCallbackMethod({
    required this.methodName,
    required this.callback,
  });

  final String methodName;
  final Function callback;
}

class _PendingOperations {
  _PendingOperations({
    required this.methodName,
    this.parameters,
    this.successCallback,
    this.errorCallback,
  });

  final String methodName;
  final dynamic parameters;
  final Function? successCallback;
  final Function? errorCallback;
}

class _PendingPushData {
  _PendingPushData({required this.link, required this.payload});

  final String link;
  final String payload;
}

/// This class contains the necessary logic of the order of method calls
/// for the correct SDK working.
///
/// Platform implementations can use this class for platform calls.
class MindboxMethodHandler {
  bool _initialized = false;
  final List<_PendingCallbackMethod> _pendingCallbackMethods = [];
  final List<_PendingOperations> _pendingOperations = [];
  final List<_PendingPushData> _pendingPushData = [];
  final String _logPrefix = '[Flutter] ';
  PushClickHandler? _pushClickHandler;
  InAppClickHandler? _inAppClickHandler;
  InAppDismissedHandler? _inAppDismissedHandler;
  TicketProvider? _ticketProvider;
  bool _methodHandlerSet = false;
  Future<void> _initFuture = Future.value();

  /// Returns native SDK version.
  Future<String> get nativeSdkVersion async =>
      await channel.invokeMethod('getSdkVersion');

  /// Initializes the SDK for further work.
  ///
  /// You can call this method multiple times to set new configuration params.
  /// Read more about [Configuration] parameter.
  Future<void> init(
      {required Configuration configuration, TicketProvider? ticketProvider}) async {
    _initFuture = _initFuture.then((_) async {
      await _init(configuration: configuration, ticketProvider: ticketProvider);
    });
    await _initFuture;
  }

  Future<void> _init(
      {required Configuration configuration, TicketProvider? ticketProvider}) async {
    try {
      //ignore: unnecessary_null_comparison
      if (ServicesBinding.instance == null) {
        throw MindboxInitializeError(
            message: 'Initialization error',
            data: 'Try to invoke \'WidgetsFlutterBinding.ensureInitialized()\' '
                'before initialization.');
      }
      if (ticketProvider != null) {
        _ticketProvider = ticketProvider;
      }
      if (!_methodHandlerSet) {
        _setMethodCallHandler();
      }
      await channel.invokeMethod('init', {
        ...configuration.toMap(),
        'hasTicketProvider': ticketProvider != null,
      });

      final pendingCallbackMethodsCopy =
      List<_PendingCallbackMethod>.from(_pendingCallbackMethods);
      for (final callbackMethod in pendingCallbackMethodsCopy) {
        channel
            .invokeMethod(callbackMethod.methodName)
            .then((result) {
          callbackMethod.callback(result ?? 'null');
        }).catchError((e) {
          _logError('Error processing pending method ${callbackMethod.methodName}: $e');
        });
      }
      final pendingOperationsCopy =
      List<_PendingOperations>.from(_pendingOperations);
      for (final operation in pendingOperationsCopy) {
        channel.invokeMethod(operation.methodName, operation.parameters).then(
                (result) {
              if (operation.successCallback != null) {
                operation.successCallback!(result);
              }
            }, onError: (e) {
          if (operation.errorCallback != null) {
            final mindboxError = _convertPlatformExceptionToMindboxError(e);
            operation.errorCallback!(mindboxError);
          } else {
            _logError('Error processing pending operation ${operation.methodName}: $e');
          }
        });
      }
      _pendingCallbackMethods.clear();
      _pendingOperations.clear();
      _logInfo('Init in Flutter');
      _initialized = true;
    } on PlatformException catch (e) {
      throw MindboxInitializeError(
          message: e.message ?? '', data: e.details ?? '');
    }
  }

  /// Returns device UUID to callback.
  void getDeviceUUID({required Function(String uuid) callback}) async {
    await _initFuture;
    if (_initialized) {
      callback(await channel.invokeMethod('getDeviceUUID'));
    } else {
      _pendingCallbackMethods.add(_PendingCallbackMethod(
          methodName: 'getDeviceUUID', callback: callback));
    }
  }

  /// Returns token to callback.
  void getToken({required Function(String token) callback}) async {
    await _initFuture;
    if (_initialized) {
      callback(await channel.invokeMethod('getToken') ?? 'null');
    } else {
      _pendingCallbackMethods.add(
          _PendingCallbackMethod(methodName: 'getToken', callback: callback));
    }
  }

  /// Returns token to callback.
  void getTokens({required Function(String token) callback}) async {
    await _initFuture;
    if (_initialized) {
      callback(await channel.invokeMethod('getTokens') ?? 'null');
    } else {
      _pendingCallbackMethods.add(
          _PendingCallbackMethod(methodName: 'getTokens', callback: callback));
    }
  }

  /// Method for managing SDK logging
  void setLogLevel({required LogLevel logLevel}) async {
    await channel.invokeMethod('setLogLevel', logLevel.index);
  }

  /// Method for sending notification permission status
  void refreshNotificationPermissionStatus() async {
    await channel.invokeMethod('refreshNotificationPermissionStatus');
  }

  /// Method for passing the advertising identifier (IDFA) to the SDK
  void setAdvertisingIdentifier(String? identifier) async {
    await channel.invokeMethod('setAdvertisingIdentifier', identifier);
  }

  /// Method for registers a list of InAppCallback instances to handle clicks
  /// and dismiss in in-apps.
  void registerInAppCallbacks({required List<InAppCallback> callbacks}) async {
    final List<String> types = [];
    bool custom = false;
    for (var element in callbacks) {
      if (element is CustomInAppCallback) {
        _inAppClickHandler = element.clickHandler;
        _inAppDismissedHandler = element.dismissedHandler;
        custom = true;
      }
      types.add(element.type);
    }

    if (custom == false &&
        (_inAppClickHandler != null || _inAppDismissedHandler != null)) {
      types.add('CustomInAppCallback');
    }

    if (types.isNotEmpty) {
      await channel.invokeMethod('registerInAppCallbacks', types);
    }
  }

  /// Method for handling push-notification click.
  void handlePushClick({
    required PushClickHandler handler,
  }) {
    _pushClickHandler = handler;
    if (_pendingPushData.isNotEmpty) {
      _logInfo('pendingPushData is not empty. Send data to methodHandler');
      for (final pushData in _pendingPushData) {
        _logInfo('invoke pushClicked method from pending list. '
            'Push data: link ${pushData.link},payload = ${pushData.payload}');
        _sendPendingPushData(pushData.link, pushData.payload);
      }
      _pendingPushData.clear();
    }
  }

  /// Method for handling In-app click.
  void handleInAppClick({
    required InAppClickHandler handler,
  }) {
    _inAppClickHandler = handler;
    registerInAppCallbacks(callbacks: [
      CustomInAppCallback(
          _inAppClickHandler ?? (id, redirectUrl, payload) => {},
          _inAppDismissedHandler ?? (id) => {}
      )
    ]);
  }

  /// Method for handling In-app dismiss.
  void handleInAppDismiss({
    required InAppDismissedHandler handler,
  }) {
    _inAppDismissedHandler = handler;
    registerInAppCallbacks(callbacks: [
      CustomInAppCallback(
          _inAppClickHandler ?? (id, redirectUrl, payload) => {},
          _inAppDismissedHandler ?? (id) => {}
      )
    ]);
  }

  /// Method for register a custom event.
  Future<void> executeAsyncOperation({
    required String operationSystemName,
    required Map<String, dynamic> operationBody,
  }) async {
    await _initFuture;
    if (_initialized) {
      channel.invokeMethod('executeAsyncOperation', [
        operationSystemName,
        jsonEncode(operationBody),
      ]);
    } else {
      _pendingOperations.add(_PendingOperations(
        methodName: 'executeAsyncOperation',
        parameters: [operationSystemName, jsonEncode(operationBody)],
      ));
    }
  }

  /// Method for executing an operation synchronously.
  Future<void> executeSyncOperation({
    required String operationSystemName,
    required Map<String, dynamic> operationBody,
    required Function(String success) onSuccess,
    required Function(MindboxError) onError,
  }) async {
    await _initFuture;
    if (_initialized) {
      channel.invokeMethod('executeSyncOperation', [
        operationSystemName,
        jsonEncode(operationBody),
      ]).then((result) {
        onSuccess(result);
      }, onError: (e) {
        final mindboxError = _convertPlatformExceptionToMindboxError(e);
        onError(mindboxError);
      });
    } else {
      _pendingOperations.add(_PendingOperations(
        methodName: 'executeSyncOperation',
        parameters: [operationSystemName, jsonEncode(operationBody)],
        successCallback: onSuccess,
        errorCallback: onError,
      ));
    }
  }

  MindboxError _convertPlatformExceptionToMindboxError(dynamic e) {
    final PlatformException exception = e;
    Map response;
    if (exception.message == null || exception.message == '') {
      return MindboxInternalError(
          message: 'Empty or null error message', data: '');
    }
    try {
      response = jsonDecode(exception.message!);
    } on FormatException catch (e) {
      return MindboxInternalError(message: e.message, data: '');
    } on Exception {
      return MindboxInternalError(message: 'Data parsing error', data: '');
    }
    if (response.containsKey('type') && response.containsKey('data')) {
      final type = response['type'];
      final Map data = response['data'];
      switch (type) {
        case 'MindboxError':
          switch (data['status']) {
            case 'ValidationError':
              return MindboxValidationError(
                message: data['validationMessages'].toString(),
                data: data.toString(),
                code: '200',
              );
            case 'ProtocolError':
              return MindboxProtocolError(
                message: data['errorMessage'].toString(),
                data: data.toString(),
                code: data['httpStatusCode'].toString(),
              );
            case 'InternalServerError':
              return MindboxServerError(
                message: data['errorMessage'].toString(),
                data: data.toString(),
                code: data['httpStatusCode'].toString(),
              );
            default:
              return MindboxInternalError(
                message: 'Unknown error status',
                data: data.toString(),
              );
          }
        case 'NetworkError':
          return MindboxNetworkError(
              message: data['errorMessage'].toString(), data: data.toString());
        case 'InternalError':
          return MindboxInternalError(
              message: data['errorMessage'].toString(), data: data.toString());
        default:
          return MindboxInternalError(
            message: 'Empty or unknown error type',
            data: data.toString(),
          );
      }
    } else {
      return MindboxInternalError(
          message: 'Response does not contain the required keys',
          data: exception.message!);
    }
  }

  /// Writes a log message to the native Mindbox logging system.
  /// [message]: The message to be logged
  /// [logLevel]: The severity level of the log message [LogLevel]
  void writeNativeLog(
      {required String message, required LogLevel logLevel}) async {
    await channel
        .invokeMethod('writeNativeLog', [_logPrefix + message, logLevel.index]);
  }

  void _setMethodCallHandler() {
    channel.setMethodCallHandler((call) {
      switch (call.method) {
        case 'getTicket':
          return _requestTicket();
        case 'pushClicked':
          _logInfo('Handle method pushClicked');
          if (_pushClickHandler != null) {
            if (call.arguments is List) {
              _logInfo('Return data from push with parameters link = '
                  '${call.arguments[0]} and payload = ${call.arguments[1]}');
              _sendPendingPushData(call.arguments[0], call.arguments[1]);
            }
          } else {
            _logInfo('pushClickHandler not set. Save push data');
            _pendingPushData.add(_PendingPushData(
                link: call.arguments[0], payload: call.arguments[1]));
          }
          break;
        case 'onInAppClick':
          if (call.arguments is List) {
            _inAppClickHandler?.call(
                call.arguments[0], call.arguments[1], call.arguments[2]);
          }
          break;
        case 'onInAppDismissed':
          if (call.arguments is String) {
            _inAppDismissedHandler?.call(call.arguments);
          }
          break;
      }
      return Future.value(true);
    });
    _methodHandlerSet = true;
  }

  Future<String?> _requestTicket() async {
    _logInfo('Handle method getTicket');
    final provider = _ticketProvider;
    if (provider == null) {
      _logInfo('Ticket provider not set. Return no ticket');
      return null;
    }
    try {
      final ticket = await provider(TicketRequest());
      if (ticket != null && ticket.isEmpty) {
        _logInfo('Ticket provider returned an empty string. Return no ticket');
        return null;
      }
      return ticket;
    } catch (e) {
      _logError('Ticket provider failed with ${e.runtimeType}. Pass the error to the SDK');
      throw PlatformException(code: 'ticketProviderFailed', message: e.toString());
    }
  }

  void _logInfo(String message) {
    writeNativeLog(message: message, logLevel: LogLevel.info);
  }

  void _logError(String message) {
    writeNativeLog(message: message, logLevel: LogLevel.error);
  }

  void _sendPendingPushData(String link, String payload) {
    try {
      _pushClickHandler?.call(link, payload);
    } catch (e) {
      _logError('error when send pending push data: $e');
    }
  }

}
