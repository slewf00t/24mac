#!/bin/zsh
# Double-click to play. Everything it needs is in this folder.
cd "${0:A:h}" && ./play.sh "$(date +%Y%m%d-%H%M%S)"
