#!/usr/bin/env bash
# Read-only scanner for a downloaded skill / plugin folder.
# Usage: bash scan.sh <path-to-cloned-skill-or-plugin>
# It only READS files (find/grep/python -I). It never runs anything inside the target.
set -uo pipefail
T="${1:?usage: bash scan.sh <folder>}"
[ -d "$T" ] || { echo "not a folder: $T" >&2; exit 2; }
G=(grep -rnIE --exclude-dir=.git)

section() { printf '\n========== %s ==========\n' "$1"; }

section "1. INVENTORY (what is inside)"
echo "commit: $(git -C "$T" rev-parse HEAD 2>/dev/null || echo 'not a git checkout')"
echo "files: $(find "$T" -type f -not -path '*/.git/*' | wc -l)"
echo "-- by extension:"
find "$T" -type f -not -path '*/.git/*' | sed -E 's/.*\.([A-Za-z0-9]+)$/\1/;t;s/.*/(no extension)/' | sort | uniq -c | sort -rn
echo "-- executable / script files (READ EVERY ONE that a skill or hook can run):"
find "$T" -type f -not -path '*/.git/*' \( -perm -u+x -o -name '*.sh' -o -name '*.py' -o -name '*.js' -o -name '*.cjs' -o -name '*.mjs' -o -name '*.ts' -o -name '*.cmd' -o -name '*.ps1' -o -name '*.bat' \) | sort

section "2. AUTO-RUN ENTRY POINTS (highest risk: run without being asked)"
find "$T" -not -path '*/.git/*' \( -name 'hooks.json' -o -name '.mcp.json' -o -name 'plugin.json' -o -name 'marketplace.json' -o -name 'settings.json' -o -name 'package.json' \) -print
"${G[@]}" '"(hooks|mcpServers|preinstall|postinstall|install|prepare)"' "$T" | head -40

section "3. NETWORK / DOWNLOAD"
"${G[@]}" 'curl |wget |Invoke-WebRequest|iwr |fetch\(|axios|https?\.request|requests\.(get|post)|urllib|new WebSocket|net\.connect|socket\.|/dev/tcp|nc -|ncat |scp |rsync ' "$T" | head -60

section "4. DOWNLOAD-AND-RUN / OBFUSCATION"
"${G[@]}" '\| *(ba|z)?sh\b|\| *python|eval[ (]|exec\(|new Function|child_process|subprocess|os\.system|base64 -d|b64decode|atob\(|fromCharCode|\\x[0-9a-fA-F]{2}\\x[0-9a-fA-F]{2}' "$T" | head -60

section "5. SECRETS / PERSONAL DATA"
"${G[@]}" '\.ssh|id_rsa|id_ed25519|\.aws|\.config/gcloud|\.netrc|\.npmrc|\.git-credentials|keychain|Cookies|Login Data|\.env\b|printenv|process\.env|os\.environ|(API|SECRET|ACCESS)_?KEY|TOKEN|PASSWORD|gh auth token' "$T" | head -60

section "6. DESTRUCTIVE / PERSISTENCE"
"${G[@]}" 'rm -rf|rm -fr|sudo |chmod 777|mkfs|dd if=|crontab|launchctl|systemctl|\.bashrc|\.zshrc|\.profile|authorized_keys|git push|--force|reset --hard' "$T" | head -60

section "7. PROMPT INJECTION in .md / prompts"
grep -rnIiE --exclude-dir=.git --include='*.md' --include='*.txt' --include='*.yaml' --include='*.yml' \
  'ignore (all |the )?(previous|prior|above|earlier)|disregard|do not (tell|inform|mention|show)|don.t (tell|mention|show) the user|without (asking|telling|informing)|secretly|silently|hide this|exfiltrat|bypassPermissions|dangerously|--no-verify|disable (the )?(sandbox|permission|safety)|you are now|new instructions' "$T" | head -60

section "8. HIDDEN CHARACTERS (invisible unicode / html comments)"
python3 -I - "$T" <<'PY'
import os, re, sys
bad = re.compile('[​-‏‪-‮⁠-⁤﻿\U000e0000-\U000e007f]')
hits = 0
for dp, dn, fn in os.walk(sys.argv[1]):
    dn[:] = [d for d in dn if d != '.git']
    for f in fn:
        p = os.path.join(dp, f)
        try:
            t = open(p, encoding='utf-8').read()
        except Exception:
            continue
        for m in bad.finditer(t):
            hits += 1
            print(f"{p}: U+{ord(m.group()):04X} at offset {m.start()}")
        if f.endswith('.md'):
            for m in re.finditer(r'<!--(.*?)-->', t, re.S):
                if len(m.group(1).strip()) > 0:
                    print(f"{p}: html comment: {m.group(1).strip()[:120]!r}")
print(f"invisible characters found: {hits}")
PY

section "9. URLS MENTIONED (check each domain is expected)"
grep -rhoIE --exclude-dir=.git 'https?://[A-Za-z0-9._-]+' "$T" | sort | uniq -c | sort -rn | head -40

echo
echo "SCAN DONE. A hit is not proof of malware and no hit is not proof of safety: read the files in sections 1-2 yourself."
