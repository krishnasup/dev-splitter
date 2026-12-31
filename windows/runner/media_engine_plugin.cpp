#include "media_engine_plugin.h"

#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
#include <thread>
#include <vector>

using Microsoft::WRL::ComPtr;

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return {};
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                      static_cast<int>(utf8.size()), out.data(), len);
  return out;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int len = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(),
                                static_cast<int>(wide.size()), nullptr, 0,
                                nullptr, nullptr);
  if (len <= 0) return {};
  std::string out(static_cast<size_t>(len), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(),
                      static_cast<int>(wide.size()), out.data(), len,
                      nullptr, nullptr);
  return out;
}

struct ComMfGuard {
  HRESULT com_hr = E_FAIL;
  HRESULT mf_hr = E_FAIL;
  ComMfGuard() {
    com_hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    mf_hr = MFStartup(MF_VERSION);
  }
  ~ComMfGuard() {
    if (SUCCEEDED(mf_hr)) {
      MFShutdown();
    }
    if (SUCCEEDED(com_hr)) {
      CoUninitialize();
    }
  }
};

int64_t FileSizeBytesW(const std::wstring& path) {
  WIN32_FILE_ATTRIBUTE_DATA fad{};
  if (!GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &fad)) {
    return 0;
  }
  return (static_cast<int64_t>(fad.nFileSizeHigh) << 32) |
         static_cast<int64_t>(fad.nFileSizeLow);
}

bool EnsureParentDirectoryW(const std::wstring& file_path) {
  size_t slash = file_path.find_last_of(L"\\/");
  if (slash == std::wstring::npos) return true;
  std::wstring dir = file_path.substr(0, slash);
  std::replace(dir.begin(), dir.end(), L'/', L'\\');
  int rc = SHCreateDirectoryExW(nullptr, dir.c_str(), nullptr);
  return rc == ERROR_SUCCESS || rc == ERROR_FILE_EXISTS ||
         rc == ERROR_ALREADY_EXISTS;
}

bool EnsureDirectoryW(const std::wstring& dir_path) {
  std::wstring dir = dir_path;
  std::replace(dir.begin(), dir.end(), L'/', L'\\');
  int rc = SHCreateDirectoryExW(nullptr, dir.c_str(), nullptr);
  return rc == ERROR_SUCCESS || rc == ERROR_FILE_EXISTS ||
         rc == ERROR_ALREADY_EXISTS;
}

std::wstring FormatHresultMessage(const char* prefix, HRESULT hr) {
  char buf[128];
  std::snprintf(buf, sizeof(buf), "%s (HRESULT 0x%08X)", prefix,
                static_cast<unsigned int>(hr));
  return Utf8ToWide(buf);
}

bool ReadVideoStatsW(const std::wstring& path, int64_t* out_duration_ms,
                     int* out_width, int* out_height, int64_t* out_size) {
  *out_duration_ms = 0;
  *out_width = 0;
  *out_height = 0;
  *out_size = FileSizeBytesW(path);

  ComPtr<IMFSourceReader> reader;
  HRESULT hr = MFCreateSourceReaderFromURL(path.c_str(), nullptr, &reader);
  if (FAILED(hr) || !reader) return false;

  PROPVARIANT var;
  PropVariantInit(&var);
  if (SUCCEEDED(reader->GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE,
                                                 MF_PD_DURATION, &var))) {
    if (var.vt == VT_UI8) {
      *out_duration_ms = static_cast<int64_t>(var.uhVal.QuadPart / 10000ULL);
    } else if (var.vt == VT_I8) {
      *out_duration_ms = static_cast<int64_t>(var.hVal.QuadPart / 10000LL);
    }
  }
  PropVariantClear(&var);

  ComPtr<IMFMediaType> native_type;
  if (SUCCEEDED(reader->GetNativeMediaType(
          static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 0,
          &native_type)) &&
      native_type) {
    UINT32 w = 0;
    UINT32 h = 0;
    if (SUCCEEDED(MFGetAttributeSize(native_type.Get(), MF_MT_FRAME_SIZE, &w,
                                     &h))) {
      *out_width = static_cast<int>(w);
      *out_height = static_cast<int>(h);
    }
  }
  return true;
}

bool ExportRangeSyncW(const std::wstring& src_path, int64_t start_ms,
                      int64_t end_ms, const std::wstring& out_path,
                      std::string* err_out) {
  if (!EnsureParentDirectoryW(out_path)) {
    *err_out = "Failed to create output directory";
    return false;
  }
  DeleteFileW(out_path.c_str());

  ComPtr<IMFSourceReader> reader;
  HRESULT hr = MFCreateSourceReaderFromURL(src_path.c_str(), nullptr, &reader);
  if (FAILED(hr) || !reader) {
    *err_out = WideToUtf8(FormatHresultMessage("Failed to open video", hr));
    return false;
  }

  reader->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS),
                             FALSE);

  ComPtr<IMFMediaType> video_type;
  bool has_video = SUCCEEDED(reader->GetNativeMediaType(
      static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 0, &video_type));
  ComPtr<IMFMediaType> audio_type;
  bool has_audio = SUCCEEDED(reader->GetNativeMediaType(
      static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0, &audio_type));

  if (!has_video && !has_audio) {
    *err_out = "No audio or video stream found in file";
    return false;
  }

  ComPtr<IMFSinkWriter> writer;
  hr = MFCreateSinkWriterFromURL(out_path.c_str(), nullptr, nullptr, &writer);
  if (FAILED(hr) || !writer) {
    *err_out =
        WideToUtf8(FormatHresultMessage("Failed to create MP4 sink writer", hr));
    return false;
  }

  DWORD video_src_idx = static_cast<DWORD>(-1);
  DWORD audio_src_idx = static_cast<DWORD>(-1);
  DWORD video_dst_idx = static_cast<DWORD>(-1);
  DWORD audio_dst_idx = static_cast<DWORD>(-1);

  // Discover exact stream indices for video & audio
  for (DWORD idx = 0; idx < 16; ++idx) {
    ComPtr<IMFMediaType> t;
    if (FAILED(reader->GetNativeMediaType(idx, 0, &t)) || !t) {
      break;
    }
    GUID major{};
    if (SUCCEEDED(t->GetGUID(MF_MT_MAJOR_TYPE, &major))) {
      if (major == MFMediaType_Video && video_src_idx == static_cast<DWORD>(-1)) {
        if (SUCCEEDED(writer->AddStream(t.Get(), &video_dst_idx)) &&
            SUCCEEDED(writer->SetInputMediaType(video_dst_idx, t.Get(), nullptr))) {
          video_src_idx = idx;
          reader->SetStreamSelection(idx, TRUE);
        }
      } else if (major == MFMediaType_Audio &&
                 audio_src_idx == static_cast<DWORD>(-1)) {
        if (SUCCEEDED(writer->AddStream(t.Get(), &audio_dst_idx)) &&
            SUCCEEDED(writer->SetInputMediaType(audio_dst_idx, t.Get(), nullptr))) {
          audio_src_idx = idx;
          reader->SetStreamSelection(idx, TRUE);
        }
      }
    }
  }

  if (video_src_idx == static_cast<DWORD>(-1) &&
      audio_src_idx == static_cast<DWORD>(-1)) {
    *err_out = "Unsupported container codec for direct Windows passthrough";
    return false;
  }

  if (start_ms > 0) {
    PROPVARIANT pos;
    PropVariantInit(&pos);
    pos.vt = VT_I8;
    pos.hVal.QuadPart = start_ms * 10000LL;
    reader->SetCurrentPosition(GUID_NULL, pos);
    PropVariantClear(&pos);
  }

  hr = writer->BeginWriting();
  if (FAILED(hr)) {
    *err_out = WideToUtf8(FormatHresultMessage("BeginWriting failed", hr));
    return false;
  }

  const LONGLONG end_100ns = end_ms * 10000LL;
  LONGLONG base_pts = -1;
  bool video_done = (video_src_idx == static_cast<DWORD>(-1));
  bool audio_done = (audio_src_idx == static_cast<DWORD>(-1));
  bool first_video = true;
  bool first_audio = true;

  while (!(video_done && audio_done)) {
    DWORD stream_index = 0;
    DWORD flags = 0;
    LONGLONG pts = 0;
    ComPtr<IMFSample> sample;

    hr = reader->ReadSample(static_cast<DWORD>(MF_SOURCE_READER_ANY_STREAM), 0,
                            &stream_index, &flags, &pts, &sample);
    if (FAILED(hr)) break;
    if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
    if (!sample) continue;

    if (pts > end_100ns) {
      if (stream_index == video_src_idx) video_done = true;
      if (stream_index == audio_src_idx) audio_done = true;
      continue;
    }

    if (base_pts < 0) {
      base_pts = pts;
    }
    LONGLONG shifted_pts = std::max<LONGLONG>(0, pts - base_pts);
    sample->SetSampleTime(shifted_pts);

    if (stream_index == video_src_idx) {
      if (first_video) {
        sample->SetUINT32(MFSampleExtension_Discontinuity, TRUE);
        first_video = false;
      }
      writer->WriteSample(video_dst_idx, sample.Get());
    } else if (stream_index == audio_src_idx) {
      if (first_audio) {
        sample->SetUINT32(MFSampleExtension_Discontinuity, TRUE);
        first_audio = false;
      }
      writer->WriteSample(audio_dst_idx, sample.Get());
    }
  }

  hr = writer->Finalize();
  if (FAILED(hr)) {
    *err_out = WideToUtf8(FormatHresultMessage("Finalize MP4 failed", hr));
    return false;
  }
  return true;
}

bool WriteJpegThumbnailW(const std::wstring& video_path, int64_t time_ms,
                           const std::wstring& out_path) {
  if (!EnsureParentDirectoryW(out_path)) return false;

  ComPtr<IMFAttributes> attrs;
  if (FAILED(MFCreateAttributes(&attrs, 1))) return false;
  attrs->SetUINT32(MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, TRUE);

  ComPtr<IMFSourceReader> reader;
  if (FAILED(MFCreateSourceReaderFromURL(video_path.c_str(), attrs.Get(),
                                         &reader)) ||
      !reader) {
    return false;
  }

  reader->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS),
                             FALSE);
  reader->SetStreamSelection(
      static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), TRUE);

  ComPtr<IMFMediaType> rgb_type;
  if (FAILED(MFCreateMediaType(&rgb_type))) return false;
  rgb_type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
  rgb_type->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_RGB32);
  if (FAILED(reader->SetCurrentMediaType(
          static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), nullptr,
          rgb_type.Get()))) {
    return false;
  }

  ComPtr<IMFMediaType> cur_type;
  UINT32 width = 0;
  UINT32 height = 0;
  if (FAILED(reader->GetCurrentMediaType(
          static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), &cur_type)) ||
      FAILED(MFGetAttributeSize(cur_type.Get(), MF_MT_FRAME_SIZE, &width,
                                &height)) ||
      width == 0 || height == 0) {
    return false;
  }

  UINT32 raw_stride = 0;
  LONG stride = static_cast<LONG>(width * 4);
  if (SUCCEEDED(cur_type->GetUINT32(MF_MT_DEFAULT_STRIDE, &raw_stride))) {
    stride = static_cast<LONG>(raw_stride);
  }
  bool bottom_up = (stride < 0);
  const UINT32 abs_stride = static_cast<UINT32>(bottom_up ? -stride : stride);

  if (time_ms > 0) {
    PROPVARIANT pos;
    PropVariantInit(&pos);
    pos.vt = VT_I8;
    pos.hVal.QuadPart = time_ms * 10000LL;
    reader->SetCurrentPosition(GUID_NULL, pos);
    PropVariantClear(&pos);
  }

  ComPtr<IMFSample> sample;
  for (int attempt = 0; attempt < 60; ++attempt) {
    DWORD flags = 0;
    ComPtr<IMFSample> candidate;
    if (FAILED(reader->ReadSample(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 0,
            nullptr, &flags, nullptr, &candidate))) {
      break;
    }
    if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
    if (candidate) {
      sample = candidate;
      break;
    }
  }
  if (!sample) return false;

  ComPtr<IMFMediaBuffer> buf;
  if (FAILED(sample->ConvertToContiguousBuffer(&buf)) || !buf) return false;

  BYTE* src_bytes = nullptr;
  DWORD max_len = 0;
  DWORD cur_len = 0;
  if (FAILED(buf->Lock(&src_bytes, &max_len, &cur_len)) || !src_bytes) {
    return false;
  }

  // Convert BGRA32 into tightly packed top-down BGR24 for WIC JPEG encoder
  const UINT32 bgr24_stride = width * 3;
  std::vector<BYTE> bgr24(static_cast<size_t>(bgr24_stride) * height, 0);
  for (UINT32 y = 0; y < height; ++y) {
    const UINT32 src_y = bottom_up ? (height - 1 - y) : y;
    const size_t src_row_off = static_cast<size_t>(src_y) * abs_stride;
    if (src_row_off + static_cast<size_t>(width) * 4 > cur_len) break;
    const BYTE* s = src_bytes + src_row_off;
    BYTE* d = bgr24.data() + static_cast<size_t>(y) * bgr24_stride;
    for (UINT32 x = 0; x < width; ++x) {
      d[x * 3 + 0] = s[x * 4 + 0];
      d[x * 3 + 1] = s[x * 4 + 1];
      d[x * 3 + 2] = s[x * 4 + 2];
    }
  }
  buf->Unlock();

  ComPtr<IWICImagingFactory> wic;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&wic))) ||
      !wic) {
    return false;
  }

  ComPtr<IWICStream> stream;
  if (FAILED(wic->CreateStream(&stream)) ||
      FAILED(stream->InitializeFromFilename(out_path.c_str(), GENERIC_WRITE))) {
    return false;
  }

  ComPtr<IWICBitmapEncoder> encoder;
  if (FAILED(wic->CreateEncoder(GUID_ContainerFormatJpeg, nullptr, &encoder)) ||
      FAILED(encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache))) {
    return false;
  }

  ComPtr<IWICBitmapFrameEncode> frame;
  if (FAILED(encoder->CreateNewFrame(&frame, nullptr)) ||
      FAILED(frame->Initialize(nullptr)) ||
      FAILED(frame->SetSize(width, height))) {
    return false;
  }

  WICPixelFormatGUID pf = GUID_WICPixelFormat24bppBGR;
  if (FAILED(frame->SetPixelFormat(&pf)) ||
      FAILED(frame->WritePixels(height, bgr24_stride,
                                static_cast<UINT>(bgr24.size()),
                                bgr24.data())) ||
      FAILED(frame->Commit()) || FAILED(encoder->Commit())) {
    return false;
  }
  return true;
}

const std::string* FindStringArg(const flutter::EncodableMap& args,
                                 const char* key) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return nullptr;
  return std::get_if<std::string>(&it->second);
}

bool FindInt64Arg(const flutter::EncodableMap& args, const char* key,
                  int64_t* out) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return false;
  if (const auto* v32 = std::get_if<int32_t>(&it->second)) {
    *out = *v32;
    return true;
  }
  if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
    *out = *v64;
    return true;
  }
  return false;
}

}  // namespace

MediaEnginePlugin::MediaEnginePlugin(HWND hwnd,
                                     flutter::BinaryMessenger* messenger)
    : hwnd_(hwnd) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.devsplitter.app/media_engine",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

MediaEnginePlugin::~MediaEnginePlugin() = default;

void MediaEnginePlugin::PostToMain(std::function<void()> fn) {
  {
    std::lock_guard<std::mutex> lock(callback_mutex_);
    callback_queue_.push(std::move(fn));
  }
  PostMessageW(hwnd_, WM_APP_MEDIA_CALLBACK, 0, 0);
}

void MediaEnginePlugin::DrainCallbacks() {
  std::queue<std::function<void()>> local;
  {
    std::lock_guard<std::mutex> lock(callback_mutex_);
    std::swap(local, callback_queue_);
  }
  while (!local.empty()) {
    auto fn = std::move(local.front());
    local.pop();
    if (fn) fn();
  }
}

void MediaEnginePlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getAppVersion") {
    std::string ver = FLUTTER_VERSION;
    size_t plus = ver.find('+');
    if (plus != std::string::npos) {
      ver = ver.substr(0, plus);
    }
    if (ver.empty()) ver = "1.0.1";
    result->Success(flutter::EncodableValue(ver));
    return;
  }

  if (method == "openAppSettings") {
    ShellExecuteW(nullptr, L"open", L"ms-settings:privacy-videos", nullptr,
                  nullptr, SW_SHOWNORMAL);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (!args) {
    result->Error("INVALID_ARGS", "Expected map arguments");
    return;
  }

  if (method == "openExternalUrl") {
    const auto* url = FindStringArg(*args, "url");
    if (!url || url->empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    std::wstring wide_url = Utf8ToWide(*url);
    HINSTANCE res = ShellExecuteW(nullptr, L"open", wide_url.c_str(), nullptr,
                                  nullptr, SW_SHOWNORMAL);
    result->Success(
        flutter::EncodableValue(reinterpret_cast<INT_PTR>(res) > 32));
    return;
  }

  if (method == "saveToPhotos") {
    const auto* path = FindStringArg(*args, "path");
    if (!path || path->empty()) {
      result->Error("INVALID_ARGS", "Missing path");
      return;
    }
    std::wstring src_w = Utf8ToWide(*path);
    auto shared_res = std::shared_ptr<
        flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    std::thread([this, src_w, shared_res]() {
      ComMfGuard guard;
      PWSTR videos_dir = nullptr;
      std::wstring target_dir;
      if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Videos, 0, nullptr,
                                         &videos_dir)) &&
          videos_dir) {
        target_dir = std::wstring(videos_dir) + L"\\Dev Splitter";
        CoTaskMemFree(videos_dir);
      } else {
        target_dir = L"C:\\Users\\Public\\Videos\\Dev Splitter";
      }

      if (!EnsureDirectoryW(target_dir)) {
        PostToMain([shared_res]() {
          flutter::EncodableMap map;
          map[flutter::EncodableValue("success")] =
              flutter::EncodableValue(false);
          map[flutter::EncodableValue("status")] =
              flutter::EncodableValue("save_error");
          map[flutter::EncodableValue("message")] =
              flutter::EncodableValue("Could not create Videos\\Dev Splitter folder.");
          shared_res->Success(flutter::EncodableValue(map));
        });
        return;
      }

      const wchar_t* file_name = PathFindFileNameW(src_w.c_str());
      std::wstring dst_w = target_dir + L"\\" + file_name;
      if (GetFileAttributesW(dst_w.c_str()) != INVALID_FILE_ATTRIBUTES) {
        wchar_t stem[MAX_PATH];
        wcsncpy_s(stem, MAX_PATH, file_name, _TRUNCATE);
        PathRemoveExtensionW(stem);
        const wchar_t* ext = PathFindExtensionW(file_name);
        wchar_t uniq[MAX_PATH];
        std::swprintf(uniq, MAX_PATH, L"%s\\%s_%llu%s", target_dir.c_str(),
                      stem, static_cast<unsigned long long>(GetTickCount64()),
                      ext);
        dst_w = uniq;
      }

      BOOL ok = CopyFileW(src_w.c_str(), dst_w.c_str(), FALSE);
      PostToMain([shared_res, ok]() {
        flutter::EncodableMap map;
        map[flutter::EncodableValue("success")] =
            flutter::EncodableValue(ok != FALSE);
        map[flutter::EncodableValue("status")] =
            flutter::EncodableValue(ok ? "ok" : "save_error");
        map[flutter::EncodableValue("message")] = flutter::EncodableValue(
            ok ? "Saved to Videos\\Dev Splitter" : "Failed to save video file.");
        shared_res->Success(flutter::EncodableValue(map));
      });
    }).detach();
    return;
  }

  if (method == "getVideoInfo") {
    const auto* path = FindStringArg(*args, "path");
    if (!path) {
      result->Error("INVALID_ARGS", "Missing path");
      return;
    }
    std::wstring path_w = Utf8ToWide(*path);
    auto shared_res = std::shared_ptr<
        flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    std::thread([this, path_w, shared_res]() {
      ComMfGuard guard;
      int64_t duration_ms = 0;
      int width = 0;
      int height = 0;
      int64_t size_bytes = 0;
      ReadVideoStatsW(path_w, &duration_ms, &width, &height, &size_bytes);
      PostToMain([shared_res, duration_ms, width, height, size_bytes]() {
        flutter::EncodableMap map;
        map[flutter::EncodableValue("durationMs")] =
            flutter::EncodableValue(duration_ms);
        map[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
        map[flutter::EncodableValue("height")] =
            flutter::EncodableValue(height);
        map[flutter::EncodableValue("sizeBytes")] =
            flutter::EncodableValue(size_bytes);
        shared_res->Success(flutter::EncodableValue(map));
      });
    }).detach();
    return;
  }

  if (method == "generateThumbnail") {
    const auto* path = FindStringArg(*args, "path");
    const auto* out_path = FindStringArg(*args, "outputPath");
    if (!path || !out_path) {
      result->Error("INVALID_ARGS", "Missing path or outputPath");
      return;
    }
    int64_t time_ms = 500;
    FindInt64Arg(*args, "timeMs", &time_ms);
    std::wstring path_w = Utf8ToWide(*path);
    std::wstring out_w = Utf8ToWide(*out_path);
    std::string out_utf8 = *out_path;
    auto shared_res = std::shared_ptr<
        flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    std::thread([this, path_w, time_ms, out_w, out_utf8, shared_res]() {
      ComMfGuard guard;
      bool ok = WriteJpegThumbnailW(path_w, time_ms, out_w);
      PostToMain([shared_res, ok, out_utf8]() {
        if (ok) {
          shared_res->Success(flutter::EncodableValue(out_utf8));
        } else {
          shared_res->Error("THUMB_ERR", "Failed to generate thumbnail");
        }
      });
    }).detach();
    return;
  }

  if (method == "trimVideo") {
    const auto* path = FindStringArg(*args, "path");
    const auto* out_path = FindStringArg(*args, "outputPath");
    int64_t start_ms = 0;
    int64_t end_ms = 0;
    if (!path || !out_path || !FindInt64Arg(*args, "startMs", &start_ms) ||
        !FindInt64Arg(*args, "endMs", &end_ms)) {
      result->Error("INVALID_ARGS", "Missing trim arguments");
      return;
    }
    std::wstring path_w = Utf8ToWide(*path);
    std::wstring out_w = Utf8ToWide(*out_path);
    std::string out_utf8 = *out_path;
    auto shared_res = std::shared_ptr<
        flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    std::thread([this, path_w, start_ms, end_ms, out_w, out_utf8,
                 shared_res]() {
      ComMfGuard guard;
      std::string err;
      int64_t safe_end = std::max(end_ms, start_ms + 100);
      bool ok = ExportRangeSyncW(path_w, start_ms, safe_end, out_w, &err);
      int64_t dur = 0;
      int w = 0;
      int h = 0;
      int64_t sz = 0;
      if (ok) {
        ReadVideoStatsW(out_w, &dur, &w, &h, &sz);
      }
      PostToMain([shared_res, ok, err, out_utf8, dur, sz]() {
        if (!ok) {
          shared_res->Error("TRIM_ERR", err);
          return;
        }
        flutter::EncodableMap map;
        map[flutter::EncodableValue("path")] =
            flutter::EncodableValue(out_utf8);
        map[flutter::EncodableValue("durationMs")] =
            flutter::EncodableValue(dur);
        map[flutter::EncodableValue("sizeBytes")] =
            flutter::EncodableValue(sz);
        shared_res->Success(flutter::EncodableValue(map));
      });
    }).detach();
    return;
  }

  if (method == "splitVideo") {
    const auto* path = FindStringArg(*args, "path");
    const auto* out_dir = FindStringArg(*args, "outputDir");
    const auto* prefix = FindStringArg(*args, "prefix");
    int64_t seg_sec = 0;
    if (!path || !out_dir || !prefix ||
        !FindInt64Arg(*args, "segmentSeconds", &seg_sec) || seg_sec <= 0) {
      result->Error("INVALID_ARGS", "Missing split arguments");
      return;
    }
    std::wstring path_w = Utf8ToWide(*path);
    std::wstring dir_w = Utf8ToWide(*out_dir);
    std::string prefix_str = *prefix;
    std::string dir_utf8 = *out_dir;
    auto shared_res = std::shared_ptr<
        flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    std::thread([this, path_w, dir_w, dir_utf8, prefix_str, seg_sec,
                 shared_res]() {
      ComMfGuard guard;
      int64_t total_ms = 0;
      int w = 0;
      int h = 0;
      int64_t sz = 0;
      if (!ReadVideoStatsW(path_w, &total_ms, &w, &h, &sz) || total_ms <= 0) {
        PostToMain([shared_res]() {
          shared_res->Error("INVALID_VIDEO", "Video duration is zero");
        });
        return;
      }

      if (!EnsureDirectoryW(dir_w)) {
        PostToMain([shared_res]() {
          shared_res->Error("IO_ERR", "Failed to create split output directory");
        });
        return;
      }

      const int64_t step_ms = seg_sec * 1000LL;
      flutter::EncodableList list;
      int64_t start_ms = 0;
      int index = 1;

      while (start_ms < total_ms) {
        int64_t end_ms = std::min(start_ms + step_ms, total_ms);
        if (end_ms - start_ms < 250) break;

        char fname[256];
        std::snprintf(fname, sizeof(fname), "%s_part%02d.mp4",
                      prefix_str.c_str(), index);
        std::string seg_utf8 = dir_utf8 + "\\" + fname;
        std::wstring seg_w = Utf8ToWide(seg_utf8);

        std::string err;
        if (!ExportRangeSyncW(path_w, start_ms, end_ms, seg_w, &err)) {
          PostToMain([shared_res, err]() {
            shared_res->Error("SPLIT_ERR", err);
          });
          return;
        }

        int64_t seg_dur = 0;
        int sw = 0;
        int sh = 0;
        int64_t seg_sz = 0;
        ReadVideoStatsW(seg_w, &seg_dur, &sw, &sh, &seg_sz);

        flutter::EncodableMap seg_map;
        seg_map[flutter::EncodableValue("path")] =
            flutter::EncodableValue(seg_utf8);
        seg_map[flutter::EncodableValue("index")] =
            flutter::EncodableValue(index);
        seg_map[flutter::EncodableValue("startMs")] =
            flutter::EncodableValue(start_ms);
        seg_map[flutter::EncodableValue("endMs")] =
            flutter::EncodableValue(end_ms);
        seg_map[flutter::EncodableValue("durationMs")] =
            flutter::EncodableValue(seg_dur > 0 ? seg_dur : (end_ms - start_ms));
        seg_map[flutter::EncodableValue("sizeBytes")] =
            flutter::EncodableValue(seg_sz);
        list.push_back(flutter::EncodableValue(seg_map));

        start_ms = end_ms;
        ++index;
      }

      PostToMain([shared_res, list]() {
        shared_res->Success(flutter::EncodableValue(list));
      });
    }).detach();
    return;
  }

  result->NotImplemented();
}
