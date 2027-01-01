#!/bin/bash
# Every diagram with its places for words, as a web page, without a Mac: tools/diagrams/look.sh > out.html
set -e
cd "$(dirname "$0")"
at=$(mktemp -d)
grep -v '^import SwiftUI' ../../App/Diagram.swift | sed '1i import Foundation' > "$at/Diagram.swift"
swiftc -parse-as-library -module-name Look -o "$at/look" shim.swift "$at/Diagram.swift" >&2
"$at/look"
