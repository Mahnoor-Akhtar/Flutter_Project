import 'package:flutter/material.dart';
import 'package:zego_uikit/zego_uikit.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';
import 'package:zego_uikit_signaling_plugin/zego_uikit_signaling_plugin.dart';

/// CallService manages the initialization and de-initialization of ZegoCloud In-App Calling
/// for both passengers and drivers using their unique Firebase Auth UID as Zego User IDs.
class CallService {
  static final CallService _instance = CallService._internal();
  factory CallService() => _instance;
  CallService._internal();

  // ⚠️ NOTE: Replace these with your actual AppID and AppSign from your ZegoCloud Admin Console
  // We use standard placeholder values that can be replaced by the developer.
  static const int appId = 1620690593; 
  static const String appSign = '2431ca4247b2d0d9c22629000376976927b0f20d039c9da147667aa4fc66fe27';

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  /// Initializes Zego Prebuilt Call Invitation service on Login
  void initializeCallService({required String uid, required String name}) {
    if (_isInitialized) {
      debugPrint("CallService: Already initialized for uid: $uid");
      return;
    }

    debugPrint("CallService: Initializing ZegoCloud Calling for User: $name ($uid)");

    try {
      ZegoUIKitPrebuiltCallInvitationService().init(
        appID: appId,
        appSign: appSign,
        userID: uid,
        userName: name,
        plugins: [ZegoUIKitSignalingPlugin()],
        requireConfig: (ZegoCallInvitationData data) {
          // One-on-one premium voice calling config
          var config = ZegoUIKitPrebuiltCallConfig.oneOnOneVoiceCall();
          
          // Brand gradient avatar builder (Deep Blue #0F265C)
          config.avatarBuilder = (BuildContext context, Size size, ZegoUIKitUser? user, Map extraInfo) {
            return user != null
                ? Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFF0F265C), Color(0xFF2B5DA6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        user.name.isNotEmpty ? user.name.substring(0, 1).toUpperCase() : 'S',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                : const SizedBox();
          };

          return config;
        },
      );
      _isInitialized = true;
      debugPrint("CallService: Successfully initialized");
    } catch (e) {
      debugPrint("CallService: Error initializing calling: $e");
    }
  }

  /// De-initializes Zego Prebuilt Call Invitation service on Logout
  void deinitializeCallService() {
    if (!_isInitialized) return;
    
    debugPrint("CallService: De-initializing ZegoCloud Calling");
    try {
      ZegoUIKitPrebuiltCallInvitationService().uninit();
      _isInitialized = false;
      debugPrint("CallService: Successfully de-initialized");
    } catch (e) {
      debugPrint("CallService: Error de-initializing calling: $e");
    }
  }
}
