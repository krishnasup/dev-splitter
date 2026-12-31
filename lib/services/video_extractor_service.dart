import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../models/video_item.dart';

class VideoExtractorService {
  static const String _desktopUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const Map<String, String> _desktopNavHeaders = {
    'User-Agent': _desktopUa,
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Sec-Fetch-Dest': 'document',
    'Sec-Fetch-Mode': 'navigate',
    'Sec-Fetch-Site': 'none',
    'Sec-Fetch-User': '?1',
    'Upgrade-Insecure-Requests': '1',
  };
  static const String _mobileUa =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
  static const String _igChars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  final Dio _dio;

  VideoExtractorService()
      : _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(minutes: 10),
            followRedirects: true,
            maxRedirects: 8,
            headers: const {'User-Agent': _mobileUa},
          ),
        );

  Future<bool> checkCompanionHealth(String backendUrl) async {
    final clean = _normalizeBackendUrl(backendUrl);
    if (clean.isEmpty) return false;
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$clean/health',
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
      return res.statusCode == 200 && res.data?['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  Future<ResolvedMedia> resolveUrl(String rawUrl, {String backendUrl = ''}) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const FormatException('Enter a valid http:// or https:// video link');
    }

    // 1. Prefer Companion Whitehole Engine (yt-dlp) when configured
    final cleanBackend = _normalizeBackendUrl(backendUrl);
    if (cleanBackend.isNotEmpty) {
      try {
        return await _resolveViaCompanion(url, cleanBackend);
      } on DioException catch (e) {
        final detail = e.response?.data is Map
            ? (e.response?.data['detail']?.toString() ?? e.message)
            : e.message;
        if (_looksLikeDirectMedia(url)) {
          return _resolveDirectMedia(url);
        }
        throw Exception('Companion Engine error: ${detail ?? "Could not resolve link"}');
      }
    }

    // 2. Direct video / HLS URL on-device
    if (_looksLikeDirectMedia(url)) {
      return _resolveDirectMedia(url);
    }

    // 3. Dedicated on-device X / Twitter extractor
    if (_isXTwitterHost(uri.host)) {
      final xMedia = await _tryResolveXTwitter(uri);
      if (xMedia != null) return xMedia;
    }

    // 4. Dedicated on-device Instagram extractor (Reels / Posts / TV / Share)
    if (_isInstagramHost(uri.host)) {
      final igMedia = await _tryResolveInstagram(uri);
      if (igMedia != null) return igMedia;
    }

    // 5. Dedicated on-device Facebook extractor (Watch / Reels / fb.watch / Share)
    if (_isFacebookHost(uri.host)) {
      final fbMedia = await _tryResolveFacebook(uri);
      if (fbMedia != null) return fbMedia;
    }

    // 6. Probe Content-Type or scrape HTML5 / OpenGraph media on-device
    return _resolveOnDevicePage(url);
  }

  bool _isXTwitterHost(String host) {
    final h = host.toLowerCase();
    return h == 'x.com' ||
        h.endsWith('.x.com') ||
        h == 'twitter.com' ||
        h.endsWith('.twitter.com') ||
        h.contains('fxtwitter.com') ||
        h.contains('vxtwitter.com') ||
        h.contains('fixupx.com') ||
        h.contains('fixvx.com');
  }

  bool _isInstagramHost(String host) {
    final h = host.toLowerCase();
    return h == 'instagram.com' ||
        h.endsWith('.instagram.com') ||
        h == 'instagr.am';
  }

  bool _isFacebookHost(String host) {
    final h = host.toLowerCase();
    return h == 'facebook.com' ||
        h.endsWith('.facebook.com') ||
        h == 'fb.watch' ||
        h == 'fb.com' ||
        h.endsWith('.fb.com');
  }

  // ---------------------------------------------------------------------------
  // X / Twitter On-Device Extractor
  // ---------------------------------------------------------------------------
  Future<ResolvedMedia?> _tryResolveXTwitter(Uri uri) async {
    final match = RegExp(r'^/([^/]+)/status/(\d+)').firstMatch(uri.path);
    if (match == null) return null;
    final user = match.group(1)!;
    final statusId = match.group(2)!;

    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://api.fxtwitter.com/$user/status/$statusId',
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );
      final tweet = res.data?['tweet'] as Map<String, dynamic>?;
      final media = tweet?['media'] as Map<String, dynamic>?;
      final videos = (media?['videos'] as List<dynamic>?) ?? const [];
      if (videos.isNotEmpty) {
        final formats = <MediaFormatOption>[];
        final firstVid = videos.first as Map<String, dynamic>;
        final variants = (firstVid['variants'] as List<dynamic>?) ??
            (firstVid['formats'] as List<dynamic>?) ??
            const [];

        final mp4Variants = variants
            .whereType<Map<String, dynamic>>()
            .where((v) {
              final url = (v['url'] as String?) ?? '';
              final ct = (v['content_type'] as String?) ?? '';
              final container = (v['container'] as String?) ?? '';
              return url.isNotEmpty &&
                  (ct.contains('mp4') ||
                      container == 'mp4' ||
                      Uri.parse(url).path.toLowerCase().endsWith('.mp4'));
            })
            .toList()
          ..sort((a, b) {
            final ba = (a['bitrate'] as num?)?.toInt() ?? 0;
            final bb = (b['bitrate'] as num?)?.toInt() ?? 0;
            return bb.compareTo(ba);
          });

        for (int i = 0; i < mp4Variants.length; i++) {
          final vUrl = mp4Variants[i]['url'] as String;
          final resTag = _extractResolutionLabel(vUrl) ?? 'MP4 #${i + 1}';
          formats.add(
            MediaFormatOption(
              id: 'x_mp4_$i',
              label: '$resTag (MP4)',
              ext: 'mp4',
              downloadUrl: vUrl,
            ),
          );
        }

        if (formats.isEmpty && firstVid['url'] is String) {
          final topUrl = firstVid['url'] as String;
          if (!topUrl.toLowerCase().contains('.m3u8')) {
            formats.add(
              MediaFormatOption(
                id: 'x_mp4_best',
                label: 'Best Quality (MP4)',
                ext: 'mp4',
                downloadUrl: topUrl,
              ),
            );
          }
        }

        if (formats.isNotEmpty) {
          final authorName =
              (tweet?['author'] as Map<String, dynamic>?)?['name']?.toString();
          final rawText = tweet?['text']?.toString() ?? '';
          final titleBase = rawText.isNotEmpty ? rawText : (authorName ?? 'X Video');
          return ResolvedMedia(
            originalUrl: uri.toString(),
            title: _sanitizeTitle(titleBase),
            uploader: authorName,
            thumbnailUrl: firstVid['thumbnail_url']?.toString(),
            durationSeconds: (firstVid['duration'] as num?)?.round(),
            formats: formats,
            extractorSource: 'On-Device X/Twitter Extractor',
          );
        }
      }
    } catch (_) {}

    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://api.vxtwitter.com/$user/status/$statusId',
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );
      final data = res.data;
      final mediaExtended = (data?['media_extended'] as List<dynamic>?) ?? const [];
      final formats = <MediaFormatOption>[];
      int idx = 1;
      for (final m in mediaExtended.whereType<Map<String, dynamic>>()) {
        final mUrl = m['url']?.toString() ?? '';
        if (mUrl.isNotEmpty && !mUrl.toLowerCase().contains('.m3u8')) {
          formats.add(
            MediaFormatOption(
              id: 'vx_$idx',
              label: 'Video #$idx (MP4)',
              ext: 'mp4',
              downloadUrl: mUrl,
            ),
          );
          idx++;
        }
      }
      if (formats.isNotEmpty) {
        final text = data?['text']?.toString() ?? 'X Video';
        return ResolvedMedia(
          originalUrl: uri.toString(),
          title: _sanitizeTitle(text),
          uploader: data?['user_name']?.toString(),
          thumbnailUrl:
              (mediaExtended.first as Map<String, dynamic>)['thumbnail_url']?.toString(),
          formats: formats,
          extractorSource: 'On-Device X/Twitter Extractor',
        );
      }
    } catch (_) {}

    return null;
  }

  // ---------------------------------------------------------------------------
  // Instagram On-Device Extractor (Page Relay JSON + GraphQL + Embed fallback)
  // ---------------------------------------------------------------------------
  Future<ResolvedMedia?> _tryResolveInstagram(Uri rawUri) async {
    Uri targetUri = rawUri;
    final cookies = <String, String>{};
    String lsd = '';

    // 0. Resolve /share/... or instagr.am short links using full Chrome document headers
    if (targetUri.path.contains('/share/') ||
        targetUri.host.toLowerCase() == 'instagr.am') {
      try {
        final r = await _dio.get<String>(
          targetUri.toString(),
          options: Options(
            headers: _desktopNavHeaders,
            responseType: ResponseType.plain,
            validateStatus: (s) => s != null && s < 400,
          ),
        );
        _collectCookies(r.headers['set-cookie'], cookies);
        final shareHtml = r.data ?? '';
        lsd = _extractInstagramLsd(shareHtml);

        final resolvedUri = _unwrapInstagramLoginNext(r.realUri);
        if (resolvedUri.path.contains('/share/')) {
          final direct = _extractInstagramFromHtml(shareHtml, targetUri.toString());
          if (direct != null) return direct;
          final canonical = _extractInstagramCanonicalUri(shareHtml);
          targetUri = canonical ?? resolvedUri;
        } else {
          targetUri = resolvedUri;
        }
      } catch (_) {}
    }

    final scMatch = RegExp(
      r'^/(?!share/)(?:[^/]+/)?(?:p|tv|reels?(?!/audio/))/([^/?#&]+)',
      caseSensitive: false,
    ).firstMatch(targetUri.path);
    if (scMatch == null) return null;

    final shortcode = scMatch.group(1)!;
    final mediaId = _instagramShortcodeToPk(shortcode);
    final isReel = targetUri.path.toLowerCase().contains('/reel');
    final primaryPageUrl = isReel
        ? 'https://www.instagram.com/reel/$shortcode/'
        : 'https://www.instagram.com/p/$shortcode/';

    // 1. Primary path: fetch post/reel page HTML with Chrome navigation headers
    // and extract Relay prefetched JSON (`xig_polaris_media`, etc.).
    try {
      final pageRes = await _dio.get<String>(
        primaryPageUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            ..._desktopNavHeaders,
            if (cookies.isNotEmpty) 'Cookie': _cookieHeader(cookies),
          },
          validateStatus: (s) => s != null && s < 400,
        ),
      );
      _collectCookies(pageRes.headers['set-cookie'], cookies);
      final pageHtml = pageRes.data ?? '';
      if (lsd.isEmpty) lsd = _extractInstagramLsd(pageHtml);

      final parsed = _extractInstagramFromHtml(pageHtml, targetUri.toString());
      if (parsed != null) return parsed;
    } catch (_) {}

    // 2. Secondary path: GraphQL PolarisLoggedOutDesktopWWWPostRootContentQuery
    if (mediaId != null) {
      try {
        if (lsd.isEmpty || !cookies.containsKey('csrftoken')) {
          final homeRes = await _dio.get<String>(
            'https://www.instagram.com/',
            options: Options(
              responseType: ResponseType.plain,
              headers: _desktopNavHeaders,
              validateStatus: (s) => s != null && s < 400,
            ),
          );
          _collectCookies(homeRes.headers['set-cookie'], cookies);
          if (lsd.isEmpty) lsd = _extractInstagramLsd(homeRes.data ?? '');
        }

        final apiHeaders = {
          'User-Agent': _desktopUa,
          'X-IG-App-ID': '936619743392459',
          'X-ASBD-ID': '359341',
          'X-IG-WWW-Claim': '0',
          'Origin': 'https://www.instagram.com',
          'Accept': '*/*',
          'Accept-Language': 'en-US,en;q=0.9',
          'Sec-Fetch-Site': 'same-origin',
          'Sec-Fetch-Mode': 'cors',
          'Sec-Fetch-Dest': 'empty',
        };

        if (!cookies.containsKey('csrftoken')) {
          try {
            final rulingRes = await _dio.get<String>(
              'https://www.instagram.com/api/v1/web/get_ruling_for_content/',
              queryParameters: {'content_type': 'MEDIA', 'target_id': mediaId},
              options: Options(
                responseType: ResponseType.plain,
                headers: {
                  ...apiHeaders,
                  if (cookies.isNotEmpty) 'Cookie': _cookieHeader(cookies),
                },
                validateStatus: (s) => s != null && s < 500,
              ),
            );
            _collectCookies(rulingRes.headers['set-cookie'], cookies);
          } catch (_) {}
        }

        final csrf = cookies['csrftoken'] ?? '';
        final gqlRes = await _dio.post<String>(
          'https://www.instagram.com/api/graphql',
          data: {
            'lsd': lsd,
            'fb_api_caller_class': 'RelayModern',
            'fb_api_req_friendly_name':
                'PolarisLoggedOutDesktopWWWPostRootContentQuery',
            'server_timestamps': 'true',
            'variables': jsonEncode({'media_id': mediaId}),
            'doc_id': '27130156389949648',
          },
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            responseType: ResponseType.plain,
            headers: {
              ...apiHeaders,
              'X-FB-Friendly-Name':
                  'PolarisLoggedOutDesktopWWWPostRootContentQuery',
              if (csrf.isNotEmpty) 'X-CSRFToken': csrf,
              if (lsd.isNotEmpty) 'X-FB-LSD': lsd,
              'X-Requested-With': 'XMLHttpRequest',
              'Referer': 'https://www.instagram.com/p/$shortcode/',
              if (cookies.isNotEmpty) 'Cookie': _cookieHeader(cookies),
            },
            validateStatus: (s) => s != null && s < 500,
          ),
        );

        final rawBody = gqlRes.data ?? '';
        if (rawBody.trimLeft().startsWith('{')) {
          final decoded = jsonDecode(rawBody);
          final info = _findInstagramMediaMap(decoded);
          if (info != null) {
            final parsed = _parseInstagramMediaObject(info, targetUri.toString());
            if (parsed != null) return parsed;
          }
        }
      } catch (_) {}
    }

    // 3. Tertiary fallback: inspect /p/<shortcode>/embed/captioned/
    try {
      final embedRes = await _dio.get<String>(
        'https://www.instagram.com/p/$shortcode/embed/captioned/',
        options: Options(
          responseType: ResponseType.plain,
          headers: _desktopNavHeaders,
          validateStatus: (s) => s != null && s < 400,
        ),
      );
      final html = embedRes.data ?? '';
      final parsed = _extractInstagramFromHtml(html, targetUri.toString());
      if (parsed != null) return parsed;

      final formats = <MediaFormatOption>[];
      final seen = <String>{};
      final patterns = [
        RegExp(r'"video_url"\s*:\s*"([^"]+)"'),
        RegExp(r'"playable_url(?:_quality_hd)?"\s*:\s*"([^"]+)"'),
        RegExp(r'https?:\\?/\\?/[^"\s\\]*fbcdn\.net[^"\s\\]+\.mp4[^"\s\\]*'),
      ];
      int idx = 1;
      for (final pattern in patterns) {
        for (final m in pattern.allMatches(html)) {
          final raw = m.groupCount >= 1 ? m.group(1)! : m.group(0)!;
          final decoded = _unescapeJsonUrl(raw);
          if (decoded.startsWith('http') && seen.add(decoded)) {
            formats.add(
              MediaFormatOption(
                id: 'ig_embed_$idx',
                label: 'Instagram Video #$idx (MP4)',
                ext: 'mp4',
                downloadUrl: decoded,
              ),
            );
            idx++;
          }
        }
      }
      if (formats.isNotEmpty) {
        return ResolvedMedia(
          originalUrl: targetUri.toString(),
          title: 'Instagram Reel $shortcode',
          formats: formats,
          extractorSource: 'On-Device Instagram Embed',
        );
      }
    } catch (_) {}

    return null;
  }

  String _extractInstagramLsd(String html) {
    final m = RegExp(r'"LSD"\s*,\s*\[\s*\]\s*,\s*\{\s*"token"\s*:\s*"([^"]+)"')
        .firstMatch(html);
    if (m != null) return m.group(1)!;
    return RegExp(r'"lsd"\s*:\s*"([^"]+)"').firstMatch(html)?.group(1) ?? '';
  }

  Uri _unwrapInstagramLoginNext(Uri uri) {
    if (!uri.path.startsWith('/accounts/login')) return uri;
    final nextParam = uri.queryParameters['next'];
    if (nextParam == null || nextParam.isEmpty) return uri;
    final nextUri = Uri.tryParse(nextParam);
    if (nextUri == null) return uri;
    return nextUri.hasScheme
        ? nextUri
        : Uri.parse('https://www.instagram.com$nextParam');
  }

  Uri? _extractInstagramCanonicalUri(String html) {
    final patterns = [
      RegExp(
        r'''<link[^>]+rel=["']canonical["'][^>]+href=["']([^"']+)["']''',
        caseSensitive: false,
      ),
      RegExp(
        r'''<meta[^>]+property=["']og:url["'][^>]+content=["']([^"']+)["']''',
        caseSensitive: false,
      ),
      RegExp(r'"canonical_url"\s*:\s*"([^"]+)"'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(html);
      if (m == null) continue;
      final raw = _unescapeJsonUrl(m.group(1)!);
      final parsed = Uri.tryParse(raw);
      if (parsed != null &&
          parsed.hasScheme &&
          !parsed.path.contains('/share/')) {
        return parsed;
      }
    }
    return null;
  }

  ResolvedMedia? _extractInstagramFromHtml(String html, String originalUrl) {
    if (html.isEmpty) return null;

    final scriptMatches = RegExp(
      r'<script[^>]*type=["\x27]application/json["\x27][^>]*>(.*?)</script>',
      dotAll: true,
      caseSensitive: false,
    ).allMatches(html);

    for (final m in scriptMatches) {
      final payload = m.group(1);
      if (payload == null ||
          (!payload.contains('video_versions') &&
              !payload.contains('video_url') &&
              !payload.contains('xig_polaris_media') &&
              !payload.contains('xdt_api__v1__media__shortcode__web_info') &&
              !payload.contains('xdt_shortcode_media'))) {
        continue;
      }
      try {
        final decoded = jsonDecode(payload);
        final mediaMap = _findInstagramMediaMap(decoded);
        if (mediaMap != null) {
          final parsed = _parseInstagramMediaObject(mediaMap, originalUrl);
          if (parsed != null) return parsed;
        }
      } catch (_) {}
    }

    // Fallback to OpenGraph og:video tags if present
    final ogMatch = RegExp(
      r'''<meta[^>]+property=["']og:video(?::secure_url|:url)?["'][^>]+content=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    if (ogMatch != null) {
      final videoUrl = _unescapeJsonUrl(ogMatch.group(1)!);
      if (videoUrl.startsWith('http')) {
        return ResolvedMedia(
          originalUrl: originalUrl,
          title: _sanitizeTitle(_extractTitle(html) ?? 'Instagram Video'),
          formats: [
            MediaFormatOption(
              id: 'ig_og_1',
              label: 'Best Quality (MP4)',
              ext: 'mp4',
              downloadUrl: videoUrl,
            ),
          ],
          extractorSource: 'On-Device Instagram Extractor',
        );
      }
    }

    return null;
  }

  Map<String, dynamic>? _findInstagramMediaMap(dynamic node) {
    if (node is Map<String, dynamic>) {
      final polaris = node['xig_polaris_media'];
      if (polaris is Map<String, dynamic>) {
        final ungated = polaris['if_not_gated_logged_out'];
        if (ungated is Map<String, dynamic> && _hasInstagramVideoFields(ungated)) {
          return ungated;
        }
        if (_hasInstagramVideoFields(polaris)) return polaris;
      }

      final webInfo = node['xdt_api__v1__media__shortcode__web_info'];
      if (webInfo is Map<String, dynamic>) {
        final items = webInfo['items'];
        if (items is List && items.isNotEmpty && items.first is Map<String, dynamic>) {
          final first = items.first as Map<String, dynamic>;
          if (_hasInstagramVideoFields(first)) return first;
        }
      }

      for (final key in const ['xdt_shortcode_media', 'shortcode_media']) {
        final scMedia = node[key];
        if (scMedia is Map<String, dynamic> && _hasInstagramVideoFields(scMedia)) {
          return scMedia;
        }
      }

      if (_hasInstagramVideoFields(node)) return node;

      for (final val in node.values) {
        final hit = _findInstagramMediaMap(val);
        if (hit != null) return hit;
      }
    } else if (node is List) {
      for (final item in node) {
        final hit = _findInstagramMediaMap(item);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  bool _hasInstagramVideoFields(Map<String, dynamic> map) {
    final vv = map['video_versions'];
    if (vv is List && vv.isNotEmpty) return true;
    final vu = map['video_url'];
    if (vu is String && vu.startsWith('http')) return true;
    final pu = map['playable_url_quality_hd'] ?? map['playable_url'];
    if (pu is String && pu.startsWith('http')) return true;
    final cm = map['carousel_media'];
    if (cm is List && cm.isNotEmpty) return true;
    final sidecar = map['edge_sidecar_to_children'];
    if (sidecar is Map && sidecar['edges'] is List) return true;
    return false;
  }

  ResolvedMedia? _parseInstagramMediaObject(
    Map<String, dynamic> info,
    String originalUrl,
  ) {
    final formats = <MediaFormatOption>[];
    final seenUrls = <String>{};

    void addUrl(String? rawUrl, String label) {
      final vUrl = rawUrl?.trim() ?? '';
      if (vUrl.startsWith('http') && seenUrls.add(vUrl)) {
        formats.add(
          MediaFormatOption(
            id: 'ig_${formats.length + 1}',
            label: label,
            ext: 'mp4',
            downloadUrl: vUrl,
          ),
        );
      }
    }

    void addVersions(List<dynamic>? versions, {String prefix = ''}) {
      if (versions == null) return;
      for (final v in versions.whereType<Map<String, dynamic>>()) {
        final vUrl = v['url']?.toString() ?? '';
        if (vUrl.isNotEmpty && seenUrls.add(vUrl)) {
          final w = (v['width'] as num?)?.toInt();
          final h = (v['height'] as num?)?.toInt();
          final res = (w != null && h != null)
              ? '${w < h ? w : h}p'
              : (formats.isEmpty ? 'Best Quality' : 'Alt #${formats.length + 1}');
          formats.add(
            MediaFormatOption(
              id: 'ig_${formats.length + 1}',
              label: '$prefix$res (MP4)',
              ext: 'mp4',
              downloadUrl: vUrl,
            ),
          );
        }
      }
    }

    addVersions(info['video_versions'] as List<dynamic>?);
    addUrl(info['playable_url_quality_hd']?.toString(), 'HD Quality (MP4)');
    addUrl(info['playable_url']?.toString(), 'Best Quality (MP4)');
    addUrl(info['video_url']?.toString(), 'Best Quality (MP4)');

    // Handle multi-slide carousel posts containing videos
    final carousel = info['carousel_media'] as List<dynamic>?;
    if (carousel != null) {
      for (int i = 0; i < carousel.length; i++) {
        final slide = carousel[i];
        if (slide is Map<String, dynamic>) {
          addVersions(
            slide['video_versions'] as List<dynamic>?,
            prefix: 'Slide ${i + 1} · ',
          );
          addUrl(slide['video_url']?.toString(), 'Slide ${i + 1} · Best (MP4)');
        }
      }
    }

    // Handle GraphQL sidecar carousel nodes (`edge_sidecar_to_children`)
    final sidecar = info['edge_sidecar_to_children'] as Map<String, dynamic>?;
    final sidecarEdges = sidecar?['edges'] as List<dynamic>?;
    if (sidecarEdges != null) {
      for (int i = 0; i < sidecarEdges.length; i++) {
        final node = (sidecarEdges[i] as Map<String, dynamic>?)?['node'];
        if (node is Map<String, dynamic>) {
          addVersions(
            node['video_versions'] as List<dynamic>?,
            prefix: 'Slide ${i + 1} · ',
          );
          addUrl(node['video_url']?.toString(), 'Slide ${i + 1} · Best (MP4)');
        }
      }
    }

    // Fallback: extract video BaseURL from DASH manifest if video_versions absent
    if (formats.isEmpty && info['video_dash_manifest'] is String) {
      final dash = info['video_dash_manifest'] as String;
      for (final m in RegExp(r'<BaseURL>(https?://[^<]+)</BaseURL>').allMatches(dash)) {
        final url = m.group(1)!.replaceAll('&amp;', '&');
        if (url.contains('.mp4')) {
          addUrl(url, formats.isEmpty ? 'DASH Video (MP4)' : 'DASH Alt #${formats.length + 1}');
        }
      }
    }

    if (formats.isEmpty) return null;

    final captionMap = info['caption'] as Map<String, dynamic>?;
    var captionText = captionMap?['text']?.toString() ?? '';
    if (captionText.isEmpty) {
      final edges = (info['edge_media_to_caption'] as Map<String, dynamic>?)?['edges']
          as List<dynamic>?;
      if (edges != null && edges.isNotEmpty) {
        captionText =
            ((edges.first as Map<String, dynamic>?)?['node'] as Map<String, dynamic>?)?['text']
                    ?.toString() ??
                '';
      }
    }
    final userMap = (info['user'] ?? info['owner']) as Map<String, dynamic>?;
    final username = userMap?['username']?.toString();
    final title = captionText.isNotEmpty
        ? captionText
        : (username != null ? 'Instagram @$username' : 'Instagram Video');

    String? thumb =
        info['display_uri']?.toString() ?? info['display_url']?.toString();
    final candidates =
        (info['image_versions2'] as Map<String, dynamic>?)?['candidates'] as List<dynamic>?;
    if (thumb == null && candidates != null && candidates.isNotEmpty) {
      thumb = (candidates.first as Map<String, dynamic>)['url']?.toString();
    }

    return ResolvedMedia(
      originalUrl: originalUrl,
      title: _sanitizeTitle(title),
      uploader: username,
      thumbnailUrl: thumb,
      durationSeconds: (info['video_duration'] as num?)?.round(),
      formats: formats,
      extractorSource: 'On-Device Instagram Extractor',
    );
  }

  String? _instagramShortcodeToPk(String rawShortcode) {
    final sc =
        rawShortcode.length > 28 ? rawShortcode.substring(0, rawShortcode.length - 28) : rawShortcode;
    BigInt id = BigInt.zero;
    final base = BigInt.from(64);
    for (int i = 0; i < sc.length; i++) {
      final idx = _igChars.indexOf(sc[i]);
      if (idx < 0) return null;
      id = id * base + BigInt.from(idx);
    }
    return id.toString();
  }

  void _collectCookies(List<String>? setCookies, Map<String, String> target) {
    if (setCookies == null) return;
    for (final header in setCookies) {
      final firstPair = header.split(';').first;
      final eq = firstPair.indexOf('=');
      if (eq > 0) {
        final name = firstPair.substring(0, eq).trim();
        final value = firstPair.substring(eq + 1).trim();
        if (value.isNotEmpty && value != '""') {
          target[name] = value;
        }
      }
    }
  }

  String _cookieHeader(Map<String, String> cookies) =>
      cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  // ---------------------------------------------------------------------------
  // Facebook On-Device Extractor (Watch / Reel / fb.watch / Video Plugin)
  // ---------------------------------------------------------------------------
  Future<ResolvedMedia?> _tryResolveFacebook(Uri rawUri) async {
    String finalUrl = rawUri.toString();
    String html = '';

    try {
      final res = await _dio.get<String>(
        finalUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: const {
            'User-Agent': _desktopUa,
            'Accept':
                'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            'Accept-Language': 'en-US,en;q=0.9',
            'Sec-Fetch-Mode': 'navigate',
            'Sec-Fetch-Site': 'none',
          },
          validateStatus: (s) => s != null && s < 400,
        ),
      );
      finalUrl = res.realUri.toString();
      html = res.data ?? '';
    } catch (_) {}

    final formats = <MediaFormatOption>[];
    final seen = <String>{};

    void addFbMatches(String sourceHtml, List<({String key, String label})> keys) {
      for (final item in keys) {
        final pattern = RegExp(
          '''["']?${item.key}["']?\\s*:\\s*["']([^"']+)["']''',
          caseSensitive: false,
        );
        for (final m in pattern.allMatches(sourceHtml)) {
          final decoded = _unescapeJsonUrl(m.group(1)!);
          if (decoded.startsWith('http') &&
              !decoded.contains('.m3u8') &&
              seen.add(decoded)) {
            formats.add(
              MediaFormatOption(
                id: 'fb_${formats.length + 1}',
                label: item.label,
                ext: 'mp4',
                downloadUrl: decoded,
              ),
            );
          }
        }
      }
    }

    if (html.isNotEmpty) {
      addFbMatches(html, const [
        (key: 'browser_native_hd_url', label: 'HD Quality (MP4)'),
        (key: 'playable_url_quality_hd', label: 'HD Quality (MP4)'),
        (key: 'hd_src_no_ratelimit', label: 'HD Quality (MP4)'),
        (key: 'hd_src', label: 'HD Quality (MP4)'),
        (key: 'browser_native_sd_url', label: 'SD Quality (MP4)'),
        (key: 'playable_url', label: 'SD Quality (MP4)'),
        (key: 'sd_src_no_ratelimit', label: 'SD Quality (MP4)'),
        (key: 'sd_src', label: 'SD Quality (MP4)'),
      ]);
    }

    // Secondary fallback: Facebook embed plugin endpoint
    if (formats.isEmpty) {
      try {
        final pluginRes = await _dio.get<String>(
          'https://www.facebook.com/plugins/video.php',
          queryParameters: {'href': finalUrl},
          options: Options(
            responseType: ResponseType.plain,
            headers: const {
              'User-Agent': _desktopUa,
              'Accept':
                  'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
              'Accept-Language': 'en-US,en;q=0.9',
              'Sec-Fetch-Mode': 'navigate',
            },
          ),
        );
        final pluginHtml = pluginRes.data ?? '';
        addFbMatches(pluginHtml, const [
          (key: 'hd_src', label: 'HD Quality (MP4)'),
          (key: 'browser_native_hd_url', label: 'HD Quality (MP4)'),
          (key: 'sd_src', label: 'SD Quality (MP4)'),
          (key: 'browser_native_sd_url', label: 'SD Quality (MP4)'),
        ]);
      } catch (_) {}
    }

    if (formats.isEmpty) return null;

    final title = _extractTitle(html) ?? 'Facebook Video';
    return ResolvedMedia(
      originalUrl: finalUrl,
      title: _sanitizeTitle(title),
      formats: formats,
      extractorSource: 'On-Device Facebook Extractor',
    );
  }

  String _unescapeJsonUrl(String raw) {
    var out = raw.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
    out = out.replaceAllMapped(
      RegExp(r'\\u([0-9a-fA-F]{4})'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
    );
    return out;
  }

  // ---------------------------------------------------------------------------
  // Optional Companion Engine (yt-dlp)
  // ---------------------------------------------------------------------------
  Future<ResolvedMedia> _resolveViaCompanion(String targetUrl, String backendUrl) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '$backendUrl/api/resolve',
      data: {'url': targetUrl},
      options: Options(receiveTimeout: const Duration(seconds: 45)),
    );
    final data = res.data ?? {};
    final rawFormats = (data['formats'] as List<dynamic>? ?? []);
    final formats = rawFormats.map((f) {
      final map = f as Map<String, dynamic>;
      final formatId = map['format_id']?.toString() ?? 'best';
      final ext = map['ext']?.toString() ?? 'mp4';
      final dlUrl = Uri.parse('$backendUrl/api/download').replace(queryParameters: {
        'url': targetUrl,
        'format_id': formatId,
      }).toString();

      return MediaFormatOption(
        id: formatId,
        label: map['label']?.toString() ?? 'Best',
        ext: ext,
        downloadUrl: dlUrl,
        filesizeBytes: (map['filesize'] as num?)?.toInt(),
        isAudioOnly: map['is_audio_only'] as bool? ?? false,
        viaCompanion: true,
      );
    }).toList();

    if (formats.isEmpty) {
      throw Exception('No downloadable streams found for this link.');
    }

    return ResolvedMedia(
      originalUrl: targetUrl,
      title: _sanitizeTitle(data['title']?.toString() ?? 'Dev Splitter Video'),
      uploader: data['uploader']?.toString(),
      thumbnailUrl: data['thumbnail']?.toString(),
      durationSeconds: (data['duration'] as num?)?.toInt(),
      formats: formats,
      extractorSource: 'Companion Engine (yt-dlp)',
    );
  }

  ResolvedMedia _resolveDirectMedia(String url) {
    final uri = Uri.parse(url);
    final lowerPath = uri.path.toLowerCase();
    final isHls = lowerPath.endsWith('.m3u8');
    final ext = isHls ? 'ts' : _inferExtFromPath(lowerPath);
    final name = uri.pathSegments.isNotEmpty && uri.pathSegments.last.isNotEmpty
        ? uri.pathSegments.last.split('.').first
        : 'DevSplitter_${DateTime.now().millisecondsSinceEpoch}';

    return ResolvedMedia(
      originalUrl: url,
      title: _sanitizeTitle(name),
      formats: [
        MediaFormatOption(
          id: isHls ? 'hls_auto' : 'direct',
          label: isHls ? 'HLS Stream (Auto Best)' : 'Direct ${ext.toUpperCase()}',
          ext: ext,
          downloadUrl: url,
          isHls: isHls,
        ),
      ],
      extractorSource: 'On-Device Direct',
    );
  }

  Future<ResolvedMedia> _resolveOnDevicePage(String url) async {
    final response = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        validateStatus: (s) => s != null && s < 400,
      ),
    );

    final contentType = response.headers.value('content-type')?.toLowerCase() ?? '';
    if (contentType.startsWith('video/') ||
        contentType.contains('mpegurl') ||
        contentType.contains('octet-stream')) {
      return _resolveDirectMedia(url);
    }

    final body = response.data ?? '';
    final pageUri = Uri.parse(url);
    final title = _extractTitle(body) ?? 'DevSplitter_${DateTime.now().millisecondsSinceEpoch}';
    final discovered = <String>{};

    final patterns = [
      RegExp(
          r'''<meta[^>]+property=["']og:video(?::secure_url|:url)?["'][^>]+content=["']([^"']+)["']''',
          caseSensitive: false),
      RegExp(
          r'''<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:video(?::secure_url|:url)?["']''',
          caseSensitive: false),
      RegExp(
          r'''<meta[^>]+name=["']twitter:player:stream["'][^>]+content=["']([^"']+)["']''',
          caseSensitive: false),
      RegExp(r'''<(?:video|source)[^>]+src=["']([^"']+)["']''', caseSensitive: false),
      RegExp(r'''https?://[^\s"'<>\\]+\.(?:mp4|m3u8|mov|m4v)(?:\?[^\s"'<>\\]*)?''',
          caseSensitive: false),
    ];

    for (final pattern in patterns) {
      for (final match in pattern.allMatches(body)) {
        final raw = match.groupCount >= 1 ? match.group(1) : match.group(0);
        if (raw == null || raw.isEmpty) continue;
        final cleaned = _unescapeJsonUrl(raw);
        final resolved = pageUri.resolve(cleaned).toString();
        if (resolved.startsWith('http')) {
          discovered.add(resolved);
        }
      }
    }

    if (discovered.isEmpty) {
      throw Exception(
        'No video stream found on-device for this link (it may be private or login-gated). For private/protected links, connect the Companion Engine in Engine Settings.',
      );
    }

    final sortedUrls = discovered.toList()
      ..sort((a, b) {
        final aHls = a.toLowerCase().contains('.m3u8') ? 1 : 0;
        final bHls = b.toLowerCase().contains('.m3u8') ? 1 : 0;
        if (aHls != bHls) return aHls.compareTo(bHls);
        return _resolutionScore(b).compareTo(_resolutionScore(a));
      });

    final hasDirectMp4 = sortedUrls.any((u) => !u.toLowerCase().contains('.m3u8'));
    final filtered = hasDirectMp4
        ? sortedUrls.where((u) => !u.toLowerCase().contains('.m3u8')).toList()
        : sortedUrls;

    final formats = <MediaFormatOption>[];
    int idx = 1;
    for (final mediaUrl in filtered.take(6)) {
      final isHls = mediaUrl.toLowerCase().contains('.m3u8');
      final ext = isHls ? 'ts' : _inferExtFromPath(Uri.parse(mediaUrl).path.toLowerCase());
      final resLabel = _extractResolutionLabel(mediaUrl);
      formats.add(
        MediaFormatOption(
          id: 'ondevice_$idx',
          label: isHls
              ? 'HLS Stream #$idx'
              : (resLabel != null
                  ? '$resLabel (${ext.toUpperCase()})'
                  : 'Stream #$idx (${ext.toUpperCase()})'),
          ext: ext,
          downloadUrl: mediaUrl,
          isHls: isHls,
        ),
      );
      idx++;
    }

    return ResolvedMedia(
      originalUrl: url,
      title: _sanitizeTitle(title),
      formats: formats,
      extractorSource: 'On-Device HTML/OG Parser',
    );
  }

  Future<void> downloadMedia({
    required MediaFormatOption format,
    required String savePath,
    required CancelToken cancelToken,
    required void Function(int received, int total, double speedBytesPerSec) onProgress,
  }) async {
    if (format.isHls) {
      await _downloadHlsPlaylist(
        playlistUrl: format.downloadUrl,
        savePath: savePath,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      return;
    }

    final start = DateTime.now();
    final response = await _dio.download(
      format.downloadUrl,
      savePath,
      cancelToken: cancelToken,
      deleteOnError: true,
      onReceiveProgress: (received, total) {
        final elapsedSec = DateTime.now().difference(start).inMilliseconds / 1000.0;
        final speed = elapsedSec > 0.2 ? received / elapsedSec : 0.0;
        onProgress(received, total, speed);
      },
    );

    final ct = response.headers.value('content-type')?.toLowerCase() ?? '';
    if (ct.contains('text/html')) {
      final f = File(savePath);
      if (await f.exists()) await f.delete();
      throw Exception('Source returned a web page instead of a video stream.');
    }

    await _validateDownloadedMediaFile(savePath);
  }

  Future<void> _validateDownloadedMediaFile(String savePath) async {
    final file = File(savePath);
    if (!await file.exists()) {
      throw Exception('Downloaded file is missing.');
    }
    final size = await file.length();
    if (size < 1024) {
      await file.delete();
      throw Exception('Downloaded file was empty or invalid ($size bytes).');
    }
    final raf = await file.open();
    try {
      final headerBytes = await raf.read(64);
      final headerStr = String.fromCharCodes(headerBytes).trimLeft().toLowerCase();
      if (headerStr.startsWith('<!doctype') ||
          headerStr.startsWith('<html') ||
          headerStr.startsWith('{')) {
        await file.delete();
        throw Exception('Link did not return a valid video file.');
      }
    } finally {
      await raf.close();
    }
  }

  Future<void> _downloadHlsPlaylist({
    required String playlistUrl,
    required String savePath,
    required CancelToken cancelToken,
    required void Function(int received, int total, double speedBytesPerSec) onProgress,
  }) async {
    String currentUrl = playlistUrl;
    String playlistBody = (await _dio.get<String>(
          currentUrl,
          cancelToken: cancelToken,
          options: Options(responseType: ResponseType.plain),
        ))
        .data ??
        '';

    if (playlistBody.contains('#EXT-X-STREAM-INF')) {
      final lines = playlistBody.split('\n').map((e) => e.trim()).toList();
      int bestBandwidth = -1;
      String? bestVariant;
      for (int i = 0; i < lines.length - 1; i++) {
        if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
          final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i]);
          final bw = int.tryParse(bwMatch?.group(1) ?? '0') ?? 0;
          final nextLine = lines[i + 1];
          if (nextLine.isNotEmpty && !nextLine.startsWith('#') && bw >= bestBandwidth) {
            bestBandwidth = bw;
            bestVariant = Uri.parse(currentUrl).resolve(nextLine).toString();
          }
        }
      }
      if (bestVariant != null) {
        currentUrl = bestVariant;
        playlistBody = (await _dio.get<String>(
              currentUrl,
              cancelToken: cancelToken,
              options: Options(responseType: ResponseType.plain),
            ))
            .data ??
            '';
      }
    }

    final baseUri = Uri.parse(currentUrl);
    final initMatch = RegExp(r'#EXT-X-MAP:URI="([^"]+)"').firstMatch(playlistBody);
    final initSegmentUrl =
        initMatch != null ? baseUri.resolve(initMatch.group(1)!).toString() : null;

    final segments = playlistBody
        .split('\n')
        .map((e) => e.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .map((line) => baseUri.resolve(line).toString())
        .toList();

    if (segments.isEmpty) {
      throw Exception('HLS playlist contains no media segments');
    }

    final allParts = <String>[
      ?initSegmentUrl,
      ...segments,
    ];

    final outFile = File(savePath);
    final sink = outFile.openWrite();
    int totalBytesDownloaded = 0;
    final start = DateTime.now();

    try {
      for (int i = 0; i < allParts.length; i++) {
        if (cancelToken.isCancelled) {
          throw DioException.requestCancelled(
            requestOptions: RequestOptions(path: allParts[i]),
            reason: 'Cancelled by user',
          );
        }
        final resp = await _dio.get<List<int>>(
          allParts[i],
          cancelToken: cancelToken,
          options: Options(responseType: ResponseType.bytes),
        );
        final bytes = resp.data ?? const <int>[];
        sink.add(bytes);
        totalBytesDownloaded += bytes.length;
        final elapsedSec = DateTime.now().difference(start).inMilliseconds / 1000.0;
        final speed = elapsedSec > 0.2 ? totalBytesDownloaded / elapsedSec : 0.0;
        final estimatedTotal =
            ((totalBytesDownloaded / (i + 1)) * allParts.length).round();
        onProgress(totalBytesDownloaded, estimatedTotal, speed);
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
  }

  int _resolutionScore(String url) {
    final dimMatch = RegExp(r'(\d{3,4})x(\d{3,4})').firstMatch(url);
    if (dimMatch != null) {
      final w = int.tryParse(dimMatch.group(1)!) ?? 0;
      final h = int.tryParse(dimMatch.group(2)!) ?? 0;
      return w * h;
    }
    final pMatch = RegExp(r'(\d{3,4})p', caseSensitive: false).firstMatch(url);
    if (pMatch != null) {
      return int.tryParse(pMatch.group(1)!) ?? 0;
    }
    return 0;
  }

  String? _extractResolutionLabel(String url) {
    final dimMatch = RegExp(r'(\d{3,4})x(\d{3,4})').firstMatch(url);
    if (dimMatch != null) {
      final w = int.tryParse(dimMatch.group(1)!) ?? 0;
      final h = int.tryParse(dimMatch.group(2)!) ?? 0;
      final shortSide = w < h ? w : h;
      if (shortSide > 0) return '${shortSide}p';
    }
    final pMatch = RegExp(r'(\d{3,4})p', caseSensitive: false).firstMatch(url);
    return pMatch != null ? '${pMatch.group(1)}p' : null;
  }

  String _normalizeBackendUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  bool _looksLikeDirectMedia(String url) {
    final lower = Uri.parse(url).path.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.m3u8');
  }

  String _inferExtFromPath(String lowerPath) {
    if (lowerPath.endsWith('.mov')) return 'mov';
    if (lowerPath.endsWith('.m4v')) return 'm4v';
    if (lowerPath.endsWith('.webm')) return 'webm';
    return 'mp4';
  }

  String? _extractTitle(String html) {
    final ogTitle = RegExp(
      r'''<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    if (ogTitle != null) return ogTitle.group(1);

    final titleTag = RegExp(r'<title[^>]*>(.*?)</title>', caseSensitive: false, dotAll: true)
        .firstMatch(html);
    return titleTag?.group(1)?.trim();
  }

  String _sanitizeTitle(String raw) {
    final clean = raw
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'[^\w\s\-().]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) return 'Dev Splitter Video';
    return clean.length > 60 ? clean.substring(0, 60).trim() : clean;
  }
}
