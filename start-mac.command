#!/bin/sh
cd "$(dirname "$0")"
if [ -f arcade ]; then chmod +x arcade && ./arcade; else cargo run --release; fi
