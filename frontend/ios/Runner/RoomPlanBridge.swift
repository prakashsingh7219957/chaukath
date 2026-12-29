// iOS Native RoomPlan LiDAR Bridge Stub (compile on macOS / Xcode 15+, iOS 16+)
// Requires Info.plist key: NSCameraUsageDescription
// Register inside AppDelegate.swift -> didFinishLaunchingWithOptions.

import Flutter
import UIKit
#if canImport(RoomPlan)
import RoomPlan
#endif

public final class RoomPlanBridge {
    private static let channelName = "com.chaukath.room_scanner"

    public static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "checkCapabilities":
                var hasLiDAR = false
                #if canImport(RoomPlan)
                if #available(iOS 16.0, *) {
                    hasLiDAR = RoomCaptureSession.isSupported
                }
                #endif
                let msg = hasLiDAR
                    ? "iPhone LiDAR RoomPlan ready for 3D wall & opening scan."
                    : "This iOS device does not have LiDAR. Using Guided 4-Wall Capture."
                result([
                    "platform": "ios",
                    "hasLiDAR": hasLiDAR,
                    "arCoreSupported": false,
                    "depthApiSupported": hasLiDAR,
                    "statusMessage": msg
                ])
            case "startNativeScan":
                // Phase C3: present RoomCaptureViewController and serialize CapturedRoom
                // walls (length in ft = meters * 3.28084), doors, and windows to RoomScanResult JSON.
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }
}
