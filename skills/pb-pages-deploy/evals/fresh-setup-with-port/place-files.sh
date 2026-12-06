#!/usr/bin/env bash
set -eu
cp -R "$(dirname "$0")/files/." .
git init -q && git remote add origin https://github.com/ChanokNimit/Club-Booking.git
