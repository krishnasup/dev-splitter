import 'dart:io';

class DevasyaAppInfo {
  final String name;
  final String description;
  final String iconUrl;
  final String productUrl;
  final String? iosUrl;
  final String? androidUrl;
  final String? smartDownloadUrl;
  final List<String> platforms;

  const DevasyaAppInfo({
    required this.name,
    required this.description,
    required this.iconUrl,
    required this.productUrl,
    this.iosUrl,
    this.androidUrl,
    this.smartDownloadUrl,
    required this.platforms,
  });

  /// Picks the best store or download link for the current device.
  String resolveSmartUrl() {
    if (Platform.isIOS) {
      return iosUrl ?? smartDownloadUrl ?? productUrl;
    }
    if (Platform.isAndroid) {
      return androidUrl ?? smartDownloadUrl ?? productUrl;
    }
    return smartDownloadUrl ?? iosUrl ?? androidUrl ?? productUrl;
  }

  String smartActionLabel() {
    if (Platform.isIOS) {
      if (iosUrl != null) return 'App Store';
      if (smartDownloadUrl != null) return 'Get App';
      return 'View';
    }
    if (Platform.isAndroid) {
      if (androidUrl != null) return 'Play Store';
      if (smartDownloadUrl != null) return 'Get App';
      return 'View';
    }
    return 'Open';
  }
}

class DevasyaCatalog {
  DevasyaCatalog._();

  static const String developerName = 'Devasya Innovations';
  static const String developerTagline =
      'Custom iOS, Android & Web Development · India';
  static const String developerLogoUrl =
      'https://devasyainnovations.com/assets/logo.png';
  static const String websiteUrl = 'https://devasyainnovations.com/';
  static const String portfolioUrl = 'https://devasyainnovations.com/portfolio/';
  static const String devSplitterUrl = 'https://devasyainnovations.com/devsplitter';
  static const String fallbackAppVersion = '1.0.1';
  static const String contactEmailUrl = 'mailto:devasyainnovations@gmail.com';

  static const List<DevasyaAppInfo> apps = [
    DevasyaAppInfo(
      name: 'HomeMed',
      description: 'Home medicine inventory, expiry alerts & storage tracker.',
      iconUrl: 'https://devasyainnovations.com/assets/homemed_icon.png',
      productUrl: 'https://devasyainnovations.com/homemed/',
      iosUrl: 'https://apps.apple.com/in/app/homemed/id6760306108',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasyainnovation.home_med',
      smartDownloadUrl: 'https://devasyainnovations.com/homemed/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'BillBabu',
      description:
          'Offline-friendly digital billing & invoicing assistant for businesses.',
      iconUrl: 'https://devasyainnovations.com/assets/billbabu_icon.png',
      productUrl: 'https://devasyainnovations.com/billbabu/',
      iosUrl: 'https://apps.apple.com/in/app/billbabu/id6767079663',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasya.bill_babu',
      smartDownloadUrl: 'https://devasyainnovations.com/billbabu/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'Notio - Notice Board',
      description:
          'Digital housing society notice board, circulars & resident updates.',
      iconUrl: 'https://devasyainnovations.com/assets/notio_icon.png',
      productUrl: 'https://devasyainnovations.com/notio/',
      iosUrl:
          'https://apps.apple.com/in/app/notio-digital-notice-board/id6761614554',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasya.notio',
      smartDownloadUrl: 'https://devasyainnovations.com/notiouser/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'Notio Society Admin',
      description:
          'Admin companion app for managing society notices and operations.',
      iconUrl:
          'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/b1/99/ef/b199ef1a-0515-4d51-4e5c-3bc6317a2061/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/512x512bb.jpg',
      productUrl: 'https://devasyainnovations.com/notio/',
      iosUrl: 'https://apps.apple.com/in/app/notio-society-admin/id6761619817',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasya.notio.admin',
      smartDownloadUrl: 'https://devasyainnovations.com/notioadmin/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'YogiDesk',
      description: 'Productivity & practice management workspace.',
      iconUrl: 'https://devasyainnovations.com/assets/yogidesk_icon.png',
      productUrl: 'https://devasyainnovations.com/yogidesk/',
      iosUrl: 'https://apps.apple.com/in/app/yogidesk/id6760190950',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasya.yogidesk',
      smartDownloadUrl: 'https://devasyainnovations.com/yogidesk/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'MotoSeva - Service',
      description:
          'Connects bike & car owners with verified workshops & live booking.',
      iconUrl:
          'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/66/ca/18/66ca1856-af90-c329-e45e-cafdbe843658/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/512x512bb.jpg',
      productUrl: 'https://devasyainnovations.com/motoseva/',
      iosUrl:
          'https://apps.apple.com/in/app/motoseva-bike-car-service/id6804105672',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.motoseva.motoseva_booking',
      smartDownloadUrl:
          'https://devasyainnovations.com/motosevabooking/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'MotoSeva Garage',
      description: 'Garage & workshop management with digital tax invoices.',
      iconUrl:
          'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/1f/4f/be/1f4fbeb2-a949-c655-a086-e0cc5a12b9bd/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/512x512bb.jpg',
      productUrl: 'https://devasyainnovations.com/motoseva/',
      iosUrl: 'https://apps.apple.com/in/app/motoseva-garage/id6804105394',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.motoseva.motoseva_garage',
      smartDownloadUrl:
          'https://devasyainnovations.com/motosevagarage/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'MS Mechanic',
      description: 'Job-card & service workflow companion for mechanics.',
      iconUrl:
          'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/b5/a2/5c/b5a25c59-9bad-238a-822f-f6c3922f143a/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/512x512bb.jpg',
      productUrl: 'https://devasyainnovations.com/motoseva/',
      iosUrl: 'https://apps.apple.com/in/app/ms-mechanic/id6804105722',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.motoseva.motoseva_mechanic',
      smartDownloadUrl:
          'https://devasyainnovations.com/motosevamechanic/download/',
      platforms: ['iOS', 'Android'],
    ),
    DevasyaAppInfo(
      name: 'GlideBar',
      description:
          'Floating Touch Bar for macOS with Glide Notes & media scrubber.',
      iconUrl: 'https://devasyainnovations.com/assets/glidebar_icon.png',
      productUrl: 'https://devasyainnovations.com/glidebar/',
      iosUrl:
          'https://apps.apple.com/in/app/glidebar-floating-touch-bar/id6807047118',
      platforms: ['macOS'],
    ),
    DevasyaAppInfo(
      name: "Don't Drop It",
      description: 'Physics-based tilt survival arcade game.',
      iconUrl: 'https://devasyainnovations.com/assets/dont_drop_app_icon.png',
      productUrl: 'https://devasyainnovations.com/dontdropit/',
      androidUrl:
          'https://play.google.com/store/apps/details?id=com.devasyainnovations.dontdropit',
      platforms: ['Android'],
    ),
    DevasyaAppInfo(
      name: 'MyEye',
      description: 'Private P2P CCTV Android camera node with RTSP & looped MP4.',
      iconUrl: 'https://devasyainnovations.com/assets/myeye_icon.png',
      productUrl: 'https://devasyainnovations.com/MyEye/',
      platforms: ['Android'],
    ),
    DevasyaAppInfo(
      name: 'Shwas Guru',
      description: 'Classical Pranayama & Yogic breathwork assistant.',
      iconUrl: 'https://devasyainnovations.com/assets/shwas_guru_icon.png',
      productUrl: 'https://devasyainnovations.com/shwasguru/',
      platforms: ['Web'],
    ),
    DevasyaAppInfo(
      name: 'NyayaDesk',
      description: 'Offline Indian legal library with bare acts & fast search.',
      iconUrl: 'https://devasyainnovations.com/assets/nyayadesk_icon.png',
      productUrl: 'https://devasyainnovations.com/nyayadesk/',
      platforms: ['Web'],
    ),
    DevasyaAppInfo(
      name: 'Tilt Drift',
      description: 'High-speed arcade evasion racing game with gyro controls.',
      iconUrl: 'https://devasyainnovations.com/assets/tiltdrift_icon.png',
      productUrl: 'https://devasyainnovations.com/tiltdrift/',
      platforms: ['Mobile'],
    ),
  ];
}
