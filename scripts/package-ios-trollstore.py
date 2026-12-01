#!/usr/bin/env python3
"""Package an unsigned iOS app with an explicit TrollStore application identifier."""

import argparse
from pathlib import Path
import plistlib
import re
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="Path to the unsigned .app bundle")
    parser.add_argument("output", type=Path, help="Path for the TrollStore .ipa")
    args = parser.parse_args()

    app = args.app.resolve(strict=True)
    output = args.output.resolve()
    if not app.is_dir() or app.suffix != ".app" or output.suffix != ".ipa":
        parser.error("Expected an .app directory and an output path ending in .ipa")
    if app in output.parents:
        parser.error("The output path must be outside the app bundle")
    if output.exists():
        parser.error(f"Output already exists: {output}")

    with (app / "Info.plist").open("rb") as file:
        info = plistlib.load(file)
    bundle_id = info["CFBundleIdentifier"]
    executable = info["CFBundleExecutable"]
    if not re.fullmatch(r"[A-Za-z0-9.-]+", bundle_id):
        parser.error("Invalid CFBundleIdentifier")
    if Path(executable).name != executable or not (app / executable).is_file():
        parser.error("CFBundleExecutable must name a file inside the app bundle")

    team_id = "TROLLTROLL"
    # Match TrollStore's defaults for unsigned apps, including the existing
    # keychain groups, while giving this app its fully qualified identity.
    entitlements = {
        "application-identifier": f"{team_id}.{bundle_id}",
        "com.apple.developer.team-identifier": team_id,
        "get-task-allow": True,
        "keychain-access-groups": [f"{team_id}.*", "com.apple.token"],
    }

    with TemporaryDirectory(prefix="ma-trollstore-") as temporary:
        staging = Path(temporary)
        payload = staging / "Payload"
        payload.mkdir()
        staged_app = payload / app.name
        subprocess.run(["ditto", app, staged_app], check=True)
        entitlement_file = staging / "entitlements.plist"
        entitlement_file.write_bytes(plistlib.dumps(entitlements))
        binary = staged_app / executable
        subprocess.run(["ldid", f"-S{entitlement_file}", binary], check=True)
        signed = plistlib.loads(subprocess.check_output(["ldid", "-e", binary]))
        if signed != entitlements:
            raise SystemExit("Entitlements in the signed executable did not match")

        archive = staging / output.name
        subprocess.run(["ditto", "-c", "-k", "--keepParent", payload, archive], check=True)
        with ZipFile(archive) as ipa:
            ipa.getinfo(f"Payload/{app.name}/{executable}")
            bad_entry = ipa.testzip()
            if bad_entry:
                raise SystemExit(f"IPA integrity check failed at {bad_entry}")
        subprocess.run(["ditto", archive, output], check=True)
    print(output)


if __name__ == "__main__":
    main()
