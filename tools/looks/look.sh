#!/bin/bash
# Every look's art and the parts of its page over a mock page, as a web page, without a Mac: tools/looks/look.sh > out.html
set -e
cd "$(dirname "$0")"
at=$(mktemp -d)
cat ../../App/Looks.swift ../../App/LookParts.swift ../../App/LookSteps.swift | grep -v '^import' | sed '1i import Foundation' > "$at/Looks.swift"
swiftc ${TYPES:+-Xfrontend -warn-long-expression-type-checking=$TYPES} -parse-as-library -module-name PageLook -o "$at/look" shim.swift "$at"/Looks.swift >&2
"$at/look"
