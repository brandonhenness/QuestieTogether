"""Exercise the release workflow with fake GitHub and CurseForge transports."""

import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools import publish as p


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.version = "0.1.0-beta.1"
        self.files = {"QuestieTogether.toc": b"## X-Curse-Project-ID: 123\n", "Core.lua": b"-- core"}
        self.companion = {"Plugin.lua": b"-- plugin"}
        self.data = p.archive(self.files, self.companion)
        self.tag = "v" + self.version
        self.event = {"action": "published", "release": {"id": 5, "tag_name": self.tag}}
        self.env = {"GITHUB_EVENT_NAME": "release", "GITHUB_REPOSITORY": "test/QuestieTogether",
                    "GITHUB_RUN_ID": "7", "GITHUB_REF": "refs/tags/" + self.tag, "GITHUB_SHA": "b" * 40,
                    "CF_API_TOKEN": "fake", "CURSEFORGE_PROJECT_ID": "123"}
        self.asset = {"name": f"QuestieTogether-{self.version}.zip", "id": 8, "state": "uploaded"}
        self.release = dict(self.event["release"], body="Release notes", draft=False, prerelease=True,
                            assets=[self.asset])
        self.statuses = []
        self.commit = self.env["GITHUB_SHA"]
        printing = patch("builtins.print")
        self.addCleanup(printing.stop)
        printing.start()
        self.mock("load_source", return_value=(self.version, self.files))
        self.mock("load_companion", return_value=self.companion)
        self.github = self.mock("gh", side_effect=self.fake_gh)
        self.cf = self.mock("curseforge", side_effect=[
            [{"id": 12, "name": "1.60.1", "gameVersionTypeID": 88568}], {"id": 777}])

    def mock(self, name, **kwargs):
        replacement = patch.object(p, name, **kwargs)
        self.addCleanup(replacement.stop)
        return replacement.start()

    def fake_gh(self, command, endpoint, *args):
        if command == "release" and endpoint == "upload":
            self.assertEqual(Path(args[1]).read_bytes(), self.data)
            return b""
        self.assertEqual(command, "api")
        base = "repos/" + self.env["GITHUB_REPOSITORY"]
        sha = self.env["GITHUB_SHA"]
        if endpoint == base + "/releases/5":
            return json.dumps(self.release)
        if endpoint == base + f"/commits/{self.tag}":
            return json.dumps({"sha": self.commit})
        if endpoint == base + "/releases/assets/8":
            self.assertIn("Accept: application/octet-stream", args)
            return self.data
        if endpoint == base + f"/commits/{sha}/statuses?per_page=100":
            return json.dumps([self.statuses])
        if endpoint == base + f"/statuses/{sha}":
            fields = dict(x.split("=", 1) for x in args if x != "-f")
            self.statuses.insert(0, fields)
            return b""
        self.fail("Unexpected GitHub call")

    def test_release_channels(self):
        for suffix, flag, channel in (("-alpha.1", True, "alpha"), ("-beta.1", True, "beta"),
                                      ("-rc.1", False, "beta"), ("", True, "beta"), ("", False, "release")):
            version = "1.0.0" + suffix
            self.assertEqual(p.release_type(version, "v" + version, flag), channel)
            self.assertEqual(p.release_type(version, version, flag), channel)
        with self.assertRaises(ValueError):
            p.release_type("1.0.0", "v1.0.1", False)

    def test_local_build_never_attaches_a_release_asset_or_uploads_to_curseforge(self):
        local = "0.2.0-local.3"
        self.tag = self.release["tag_name"] = self.event["release"]["tag_name"] = "v" + local
        self.env["GITHUB_REF"] = "refs/tags/" + self.tag
        self.release["assets"] = []
        with patch.object(p, "load_source", return_value=(local, self.files)):
            for prerelease in (True, False):
                self.release["prerelease"] = prerelease
                with self.subTest(prerelease=prerelease), self.assertRaisesRegex(ValueError, "Local builds"):
                    p.publish(self.event, self.env)
        self.assertFalse(any(c.args[0] == "release" for c in self.github.call_args_list))
        self.cf.assert_not_called()

    def test_forever_version_must_be_unique_and_match_type(self):
        correct = {"gameVersionTypeID": 88568, "name": "1.60.1", "id": 12}
        for versions in ([], [dict(correct, gameVersionTypeID=517)], [dict(correct, name="1.60.0")],
                         [correct, correct], [dict(correct, id=0)], [dict(correct, id=True)]):
            with self.assertRaises(ValueError):
                p.forever_id(versions)

    def test_release_forwards_exact_asset_and_beta_metadata_once(self):
        self.asset["digest"] = "sha256:" + hashlib.sha256(self.data).hexdigest()
        p.publish(self.event, self.env)
        p.publish(self.event, self.env)
        self.assertEqual(self.cf.call_count, 2)
        self.cf.assert_any_call("/game/wow/versions", "fake")
        path, token, body, header = self.cf.call_args.args
        self.assertEqual(path, "/projects/123/upload-file")
        self.assertEqual(token, "fake")
        boundary = header.split("boundary=")[1].encode()
        metadata = json.loads(body.split(b"\r\n\r\n", 1)[1].split(b"\r\n", 1)[0])
        self.assertEqual(metadata["gameVersions"], [12])
        self.assertEqual(metadata["releaseType"], "beta")
        self.assertEqual(metadata["changelog"], self.release["body"])
        self.assertEqual(metadata["relations"]["projects"], [
            {"slug": dep, "type": "requiredDependency"} for dep in ("questie", "questiedb")])
        self.assertIn(f'filename="{self.asset["name"]}"'.encode(), body)
        self.assertTrue(body.endswith(b"\r\n\r\n" + self.data + b"\r\n--" + boundary + b"--\r\n"))
        self.assertEqual([s["state"] for s in self.statuses], ["success", "pending"])
        self.assertIn("File 777", self.statuses[0]["description"])

    def test_missing_zip_is_built_and_attached(self):
        self.release["assets"] = []
        with tempfile.TemporaryDirectory() as tmp, patch.object(p, "ROOT", Path(tmp)):
            p.publish(self.event, self.env)
            self.assertEqual((Path(tmp) / "dist" / self.asset["name"]).read_bytes(), self.data)
            self.assertTrue(any(c.args[:2] == ("release", "upload") for c in self.github.call_args_list))

    def test_modified_extra_or_wrong_archive_never_publishes(self):
        for changed in (dict(self.files, extra=b"extra"), dict(self.files, **{"Core.lua": b"-- edit"})):
            self.data = p.archive(changed, self.companion)
            with self.assertRaises(ValueError):
                p.publish(self.event, self.env)
        self.asset["name"] = "OtherAddon.zip"
        with self.assertRaises(ValueError):
            p.publish(self.event, self.env)
        self.cf.assert_not_called()

    def test_unpublished_event_and_misconfiguration_do_not_upload(self):
        for env in (dict(self.env, GITHUB_EVENT_NAME="push"), dict(self.env, CURSEFORGE_PROJECT_ID="456"),
                    dict(self.env, CF_API_TOKEN=""), dict(self.env, GITHUB_REF="refs/heads/main")):
            with self.assertRaises(ValueError):
                p.publish(self.event, env)
        self.release["draft"] = True
        with self.assertRaises(ValueError):
            p.publish(self.event, self.env)
        self.cf.assert_not_called()

    def test_unconfirmed_upload_stops_duplicate_retry(self):
        self.cf.side_effect = [[{"id": 12, "name": "1.60.1", "gameVersionTypeID": 88568}], {}]
        with self.assertRaisesRegex(RuntimeError, "No confirmed"):
            p.publish(self.event, self.env)
        with self.assertRaisesRegex(RuntimeError, "previous upload"):
            p.publish(self.event, self.env)
        self.assertEqual(self.cf.call_count, 2)

    def test_changed_tag_stops_upload(self):
        self.commit = "a" * 40
        with self.assertRaisesRegex(ValueError, "tag has moved"):
            p.publish(self.event, self.env)
        self.cf.assert_not_called()

    def test_definitive_rejection_allows_rerun(self):
        versions = [{"id": 12, "name": "1.60.1", "gameVersionTypeID": 88568}]
        self.cf.side_effect = [versions, p.Rejected("HTTP 403"), versions, {"id": 888}]
        with self.assertRaises(p.Rejected):
            p.publish(self.event, self.env)
        self.assertEqual(self.statuses[0]["state"], "failure")
        p.publish(self.event, self.env)
        self.assertEqual(self.statuses[0]["state"], "success")
