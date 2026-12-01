#!/bin/zsh
set -e
cd "$(dirname "$0")/.."
files=(${(f)"$(ls 'Sakura Guitar'/Core/*.swift | grep -v GuitarAudio.swift)"})
swiftc -O "${files[@]}" Tests/GuitarCoreChecks.swift -o /tmp/sakura-guitar-checks
/tmp/sakura-guitar-checks
