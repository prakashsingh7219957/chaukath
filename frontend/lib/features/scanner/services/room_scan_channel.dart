import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/room_scan_models.dart';

/// Platform bridge to native Android ARCore / iOS RoomPlan LiDAR scanners.
/// Gracefully reports exact hardware capability and never fabricates sensor data.
class RoomScanChannel {
  static const MethodChannel _channel =
      MethodChannel('com.chaukath.room_scanner');

  static Future<ScanCapabilities> checkCapabilities() async {
    if (kIsWeb) {
      return const ScanCapabilities(
        platform: 'web',
        hasLiDAR: false,
        arCoreSupported: false,
        depthApiSupported: false,
        statusMessage: 'Browser mode — use Guided 4-Wall Capture.',
      );
    }
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('checkCapabilities');
      if (res == null) return ScanCapabilities.fallback;
      return ScanCapabilities(
        platform: res['platform']?.toString() ??
            (Platform.isIOS ? 'ios' : 'android'),
        hasLiDAR: res['hasLiDAR'] == true,
        arCoreSupported: res['arCoreSupported'] == true,
        depthApiSupported: res['depthApiSupported'] == true,
        statusMessage: res['statusMessage']?.toString() ??
            'Ready for Guided 4-Wall Capture.',
      );
    } catch (_) {
      return ScanCapabilities(
        platform: Platform.isIOS ? 'ios' : 'android',
        hasLiDAR: false,
        arCoreSupported: false,
        depthApiSupported: false,
        statusMessage:
            'Using Guided 4-Wall Capture (ARCore/LiDAR native module not active on this device).',
      );
    }
  }

  /// Launches native AR/LiDAR scan when available; returns null if unavailable
  /// or cancelled so the UI falls back seamlessly to Guided 4-Wall Capture.
  static Future<Map<String, dynamic>?> startNativeScan() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMapMethod<String, dynamic>('startNativeScan');
    } catch (_) {
      return null;
    }
  }
}
