"""Verify runtime textures and the release ZIP entirely in memory."""

import io
import unittest
import zipfile
from itertools import chain
from pathlib import Path
from unittest.mock import patch

from tools import package


class SettingsTests(unittest.TestCase):
    def test_account_preferences_and_legacy_source_use_distinct_scopes(self):
        metadata, files = package._manifest(package.ROOT, package.ADDON)
        self.assertEqual(metadata["SavedVariables"], "QuestieTogetherAccountDB")
        self.assertEqual(metadata["SavedVariablesPerCharacter"], "QuestieTogetherDB")
        for key in ("SavedVariables", "SavedVariablesPerCharacter"):
            broken = dict(metadata)
            del broken[key]
            with self.subTest(key=key), patch.object(package, "_manifest", return_value=(broken, files)):
                with self.assertRaisesRegex(ValueError, "settings"):
                    package.load_source()


class TextureTests(unittest.TestCase):
    def test_runtime_textures_are_packaged_unchanged_once(self):
        version, files = package.load_source()
        companion = package.load_companion(version)
        data = package.archive(files, companion)
        self.assertEqual(data, package.archive(files, companion))
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            names = [name for name in archive.namelist() if name.endswith(".tga")]
            self.assertEqual(names, [
                "QuestieTogether/ChatLogo.tga",
                "QuestieTogether/ObjectMarkers.tga",
                "QuestieTogether/Pin.tga",
                "QuestieTogether/ToastGlow.tga",
                "QuestieTogether/ToastRim.tga",
                "QuestieTogether/ToastShimmer.tga",
            ])
            for name in names:
                self.assertEqual(archive.read(name), (package.ROOT / Path(name).name).read_bytes())

    def test_reject_wrong_headers_and_pixel_lengths(self):
        for name in package.TEXTURES:
            path = package.ROOT / name
            data = path.read_bytes()
            for offset in (2, 12, 14, 16, 17):
                broken = bytearray(data)
                broken[offset] ^= 1
                with self.subTest(name=name, offset=offset), patch.object(Path, "read_bytes", return_value=bytes(broken)):
                    with self.assertRaises(ValueError):
                        package._read(path)
            for broken in (data[:-1], data + b"\0"):
                with self.subTest(name=name, size=len(broken)), patch.object(Path, "read_bytes", return_value=broken):
                    with self.assertRaises(ValueError):
                        package._read(path)

    def additive_rows(self, name, width, height):
        texture = package._read(package.ROOT / name)
        self.assertEqual(texture[12:18], bytes((width, 0, height, 0, 32, 8)))
        pixels = texture[18:]
        alpha = pixels[3::4]
        # All four channels fade together so additive blending cannot
        # reveal bright RGB values in otherwise transparent pixels.
        for channel in range(3):
            self.assertEqual(pixels[channel::4], alpha)
        return [alpha[y * width:(y + 1) * width] for y in range(height)]

    def icon_rows(self, name):
        rows = self.additive_rows(name, 128, 128)
        for line in chain(rows, zip(*rows)):
            self.assertFalse(any(line[:6]) or any(line[-6:]))
        return rows

    def test_glow_fades_smoothly_to_a_clear_border(self):
        rows = self.icon_rows("ToastGlow.tga")
        for y in (63, 64):
            self.assertEqual(rows[y][63:65], b"\xff\xff")
        for line in chain(rows, zip(*rows)):
            for inward in (line[:64], line[64:][::-1]):
                self.assertTrue(all(0 <= b - a <= 20 for a, b in zip(inward, inward[1:])))

    def test_rim_lights_the_border_without_covering_the_icon(self):
        rows = self.icon_rows("ToastRim.tga")
        for row in rows[28:100]:
            self.assertFalse(any(row[28:100]))
        # Along all four straight sides, the rim should peak near the
        # icon's edge and fall smoothly toward the outside of the texture.
        for line in chain(rows[32:96], list(zip(*rows))[32:96]):
            for inward in (line[:64], line[64:][::-1]):
                peak = inward.index(max(inward))
                self.assertLessEqual(abs(peak - 20), 2)
                self.assertGreater(inward[peak], 245)
                self.assertTrue(all(0 <= b - a <= 32 for a, b in zip(inward[:peak], inward[1:])))

    def test_shimmer_is_one_soft_diagonal_highlight(self):
        peaks = []
        for row in self.additive_rows("ToastShimmer.tga", 64, 32):
            self.assertFalse(any(row[:4]) or any(row[-4:]))
            brightest = max(row)
            self.assertGreater(brightest, 245)
            # A subpixel peak can round to two adjacent pixels.
            self.assertLessEqual(row.count(brightest), 2)
            peak = row.index(brightest)
            for slope in (row[:peak + 1], row[peak:][::-1]):
                self.assertTrue(all(0 <= b - a <= 32 for a, b in zip(slope, slope[1:])))
            peaks.append(peak)
        # The TGA starts at the bottom left. The highlight crosses the
        # midpoint and moves right without discontinuities between rows.
        self.assertLess(peaks[0], 26)
        self.assertGreater(peaks[-1], 37)
        self.assertTrue(all(0 <= b - a <= 1 for a, b in zip(peaks, peaks[1:])))
