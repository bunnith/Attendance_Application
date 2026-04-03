import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/app_constants.dart';

final deviceServiceProvider = Provider<DeviceService>((ref) => DeviceService());

class DeviceService {
  final _storage = const FlutterSecureStorage();
  final _deviceInfo = DeviceInfoPlugin();

  Future<String> getDeviceUuid() async {
    // Check cached UUID first
    String? uuid = await _storage.read(key: AppConstants.deviceUuidKey);
    if (uuid != null) return uuid;

    // Generate from device info
    if (Platform.isAndroid) {
      final info = await _deviceInfo.androidInfo;
      uuid = info.id;
    } else if (Platform.isIOS) {
      final info = await _deviceInfo.iosInfo;
      uuid = info.identifierForVendor ?? 'ios-unknown';
    } else {
      uuid = 'unknown-device';
    }

    await _storage.write(key: AppConstants.deviceUuidKey, value: uuid);
    return uuid;
  }

  Future<String> getDeviceName() async {
    if (Platform.isAndroid) {
      final info = await _deviceInfo.androidInfo;
      return '${info.brand} ${info.model}';
    } else if (Platform.isIOS) {
      final info = await _deviceInfo.iosInfo;
      return info.name;
    }
    return 'Unknown Device';
  }

  String getOs() {
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'unknown';
  }
}
