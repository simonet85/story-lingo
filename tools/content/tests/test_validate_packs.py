from __future__ import annotations

import json
import shutil
from pathlib import Path
from typing import Callable

import pytest

from tools.content.validate_packs import (
    DEFAULT_CONTENT_DIR,
    GENRES,
    main,
    validate_pack,
)

PACK_NAMES = sorted(
    path.name
    for path in DEFAULT_CONTENT_DIR.iterdir()
    if (path / "manifest.json").is_file()
)


def copy_pack(tmp_path: Path, name: str = "speckled-band-b1") -> Path:
    target = tmp_path / "assets" / "content" / name
    shutil.copytree(DEFAULT_CONTENT_DIR / name, target)
    return target


def rewrite(path: Path, mutate: Callable[[dict], None]) -> None:
    payload = json.loads(path.read_text(encoding="utf-8"))
    mutate(payload)
    path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def chapter_path(pack: Path, chapter_id: str = "chapter-01") -> Path:
    return pack / "chapters" / f"{chapter_id}.json"


@pytest.mark.parametrize("pack_name", PACK_NAMES)
def test_shipped_packs_are_valid(pack_name: str) -> None:
    assert validate_pack(DEFAULT_CONTENT_DIR / pack_name) == []


def test_chapter_audio_must_match_tokens(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    rewrite(
        chapter_path(pack),
        lambda chapter: chapter["audio"]["words"][3].update(text="wrong"),
    )

    errors = validate_pack(pack, root=tmp_path)

    assert any("does not match chapter token" in error for error in errors)


def test_audio_duration_must_cover_the_last_timing(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)

    def truncate(chapter: dict) -> None:
        chapter["audio"]["durationMs"] = chapter["audio"]["words"][-1]["endMs"] - 1

    rewrite(chapter_path(pack), truncate)

    errors = validate_pack(pack, root=tmp_path)

    assert any("is before the last word end" in error for error in errors)


def test_missing_audio_file_is_reported(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    (pack / "audio" / "chapter-01.mp3").unlink()

    errors = validate_pack(pack, root=tmp_path)

    assert any("file not found" in error for error in errors)


def test_unknown_vocab_id_is_reported(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)

    def inject(chapter: dict) -> None:
        for paragraph in chapter["paragraphs"]:
            for segment in paragraph["segments"]:
                if segment.get("vocabId") is None:
                    segment["vocabId"] = "ghost"
                    return

    rewrite(chapter_path(pack), inject)

    errors = validate_pack(pack, root=tmp_path)

    assert any('unknown vocabId "ghost"' in error for error in errors)


def test_unused_vocabulary_is_reported(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)

    def add_orphan(chapter: dict) -> None:
        orphan = dict(chapter["vocabulary"][0])
        orphan["id"] = "orphan"
        chapter["vocabulary"].append(orphan)

    rewrite(chapter_path(pack), add_orphan)

    errors = validate_pack(pack, root=tmp_path)

    assert any('"orphan" is never used' in error for error in errors)


def test_manifest_chapter_numbers_must_be_contiguous(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    rewrite(pack / "manifest.json", lambda m: m["chapters"][1].update(number=1))

    errors = validate_pack(pack, root=tmp_path)

    assert any("duplicate chapter number" in error for error in errors)


def test_manifest_genres_must_be_non_empty_strings(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    rewrite(pack / "manifest.json", lambda m: m.update(genres=["mystery", " "]))

    errors = validate_pack(pack, root=tmp_path)

    assert any("manifest.genres[1]" in error for error in errors)


def test_manifest_genre_must_be_known(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    rewrite(pack / "manifest.json", lambda m: m.update(genres=["western"]))

    errors = validate_pack(pack, root=tmp_path)

    assert any("unknown genre 'western'" in error for error in errors)


def test_manifest_genres_cannot_be_empty(tmp_path: Path) -> None:
    pack = copy_pack(tmp_path)
    rewrite(pack / "manifest.json", lambda m: m.update(genres=[]))

    errors = validate_pack(pack, root=tmp_path)

    assert any("non-empty JSON array" in error for error in errors)


def test_shipped_content_holds_six_books() -> None:
    assert len(PACK_NAMES) == 6


def test_shipped_packs_declare_genres_and_access() -> None:
    expected_free = {
        "sleepy-hollow-a2": True,
        "speckled-band-b1": True,
        "frankenstein-b2": True,
        "wizard-oz-a2": False,
        "jekyll-hyde-b1": False,
        "rue-morgue-b2": False,
    }
    for name in PACK_NAMES:
        manifest = json.loads(
            (DEFAULT_CONTENT_DIR / name / "manifest.json").read_text(
                encoding="utf-8"
            )
        )
        assert manifest["genres"], name
        assert set(manifest["genres"]) <= GENRES, name
        assert manifest["isFree"] is expected_free[name], name


def test_shipped_packs_cover_two_books_per_level() -> None:
    levels: list[str] = []
    for name in PACK_NAMES:
        manifest = json.loads(
            (DEFAULT_CONTENT_DIR / name / "manifest.json").read_text(
                encoding="utf-8"
            )
        )
        levels.append(manifest["level"])
    assert sorted(levels) == ["a2", "a2", "b1", "b1", "b2", "b2"]


def test_cli_validates_every_pack(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    pack = copy_pack(tmp_path)
    content_dir = tmp_path / "assets" / "content"

    assert main([str(content_dir)]) == 0
    assert "OK speckled-band-b1" in capsys.readouterr().out

    rewrite(
        chapter_path(pack),
        lambda chapter: chapter["audio"]["words"][3].update(text="wrong"),
    )

    assert main([str(content_dir)]) == 1
    assert "does not match chapter token" in capsys.readouterr().err