import os
import re
import tempfile
from pathlib import Path
from typing import Any

from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel
from starlette.background import BackgroundTask
import yt_dlp

app = FastAPI(title="Dev Splitter Companion Engine", version="1.0.0")


class ResolveRequest(BaseModel):
    url: str


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok", "engine": "dev-splitter-yt-dlp"}


@app.post("/api/resolve")
def resolve_media(req: ResolveRequest) -> dict[str, Any]:
    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "noplaylist": True,
        "skip_download": True,
    }
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(req.url, download=False)
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    if not info:
        raise HTTPException(status_code=404, detail="No media info returned")

    formats_out: list[dict[str, Any]] = []
    seen_labels: set[str] = set()

    # Always offer a top combined best-MP4 preset
    formats_out.append(
        {
            "format_id": "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
            "label": "Best Quality (Auto MP4)",
            "ext": "mp4",
            "filesize": info.get("filesize_approx") or info.get("filesize"),
            "is_audio_only": False,
        }
    )

    for fmt in reversed(info.get("formats", [])):
        vcodec = fmt.get("vcodec") or "none"
        acodec = fmt.get("acodec") or "none"
        height = fmt.get("height")
        ext = fmt.get("ext") or "mp4"

        if vcodec != "none" and height:
            label = f"{height}p HD" if height >= 720 else f"{height}p"
            if label in seen_labels:
                continue
            seen_labels.add(label)
            fmt_selector = (
                f"{fmt['format_id']}+bestaudio[ext=m4a]/best[height<={height}][ext=mp4]/best"
                if acodec == "none"
                else str(fmt["format_id"])
            )
            formats_out.append(
                {
                    "format_id": fmt_selector,
                    "label": label,
                    "ext": "mp4",
                    "filesize": fmt.get("filesize") or fmt.get("filesize_approx"),
                    "is_audio_only": False,
                }
            )

    formats_out.append(
        {
            "format_id": "bestaudio[ext=m4a]/bestaudio",
            "label": "Audio Only (M4A)",
            "ext": "m4a",
            "filesize": None,
            "is_audio_only": True,
        }
    )

    return {
        "title": info.get("title") or "Dev Splitter Video",
        "uploader": info.get("uploader"),
        "thumbnail": info.get("thumbnail"),
        "duration": info.get("duration"),
        "formats": formats_out[:8],
    }


@app.get("/api/download")
def download_media(
    url: str = Query(...),
    format_id: str = Query("best[ext=mp4]/best"),
) -> FileResponse:
    tmp_dir = tempfile.mkdtemp(prefix="dev_splitter_")
    out_tmpl = os.path.join(tmp_dir, "%(title).60s.%(ext)s")
    is_audio = "bestaudio" in format_id and "+" not in format_id

    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "noplaylist": True,
        "format": format_id,
        "outtmpl": out_tmpl,
        "merge_output_format": "m4a" if is_audio else "mp4",
    }

    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=True)
            downloaded = Path(ydl.prepare_filename(info))
            if not downloaded.exists():
                candidates = list(Path(tmp_dir).glob("*"))
                if not candidates:
                    raise HTTPException(status_code=500, detail="Download produced no file")
                downloaded = candidates[0]
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    safe_name = re.sub(r"[^\w\-. ]", "_", downloaded.name)

    def cleanup() -> None:
        for p in Path(tmp_dir).glob("*"):
            p.unlink(missing_ok=True)
        Path(tmp_dir).rmdir()

    return FileResponse(
        path=str(downloaded),
        filename=safe_name,
        media_type="audio/mp4" if is_audio else "video/mp4",
        background=BackgroundTask(cleanup),
    )
