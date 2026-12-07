#!/bin/bash
# Double-click in Finder to build (first run takes a minute) and start the Stroop test.
cd "$(dirname "$0")" || exit 1
exec swift run -c release StroopTest
