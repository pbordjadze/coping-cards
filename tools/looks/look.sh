#!/bin/bash
# Every look's art over a mock page, as a web page, without a Mac: tools/looks/look.sh > out.html
set -e
cd "$(dirname "$0")"
at=$(mktemp -d)
grep -v '^import CardKit' ../../App/Looks.swift > "$at/Looks.swift"
swiftc -O -parse-as-library -module-name PageLook -o "$at/look" shim.swift "$at"/Looks.swift >&2
"$at/look"
