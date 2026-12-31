"""Why signing failed, from Xcode's own logs of what it asked Apple (app.yml). Prints which app groups each bundle id
holds, and the request behind each refusal. Lines that could carry a token, a cookie or an address are left out."""
import glob, os, re

HIDE = re.compile(r"bearer|authorization|cookie|eyJ|@[\w-]+\.|x-apple-(?!request)|session", re.I)
seen = set()
for root in {os.environ.get("TMPDIR", "/tmp"), "/var/folders"}:
    for path in glob.glob(f"{root}/**/*.xcdistributionlogs/**/*", recursive=True):
        real = os.path.realpath(path)
        if real in seen or not os.path.isfile(real):
            continue
        seen.add(real)
        text = open(real, errors="replace").read()
        lines = [l[:300] for l in text.splitlines()]
        told = set()
        # what each capability is tied to: the group's own identifier and name appear only when it is assigned
        for i, line in enumerate(lines):
            if re.search(r'"appGroups"\s*:\s*\{|"type"\s*:\s*"appGroups"|group\.com\.', line):
                told.update(range(i, min(i + 9, len(lines))))
            if "NOT_AUTHORIZED" in line:
                told.update(range(max(0, i - 45), min(i + 8, len(lines))))
        if told:
            print(f"===== {os.path.basename(real)}")
            last = None
            for i in sorted(told):
                if last is not None and i > last + 1:
                    print("  ...")
                last = i
                if not HIDE.search(lines[i]):
                    print(lines[i])
