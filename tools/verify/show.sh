#!/bin/sh
# show.sh <from> <to> (hex, 4 digits): compact view of fury_disassembly.txt
awk -v a="$1" -v b="$2" '($1 "x")>=(a "x") && ($1 "x")<=(b "x")' "$(dirname "$0")/fury_disassembly.txt" | sed 's/ word ptr//g;s/ byte ptr/ b/g;s/0x//g;s/, /,/g' | awk '{k=$1; $1=""; if (length(l)>150){print l; l=""} l=l (l==""?"":" |") k ":" $0; if ($2 ~ /^(ret|jmp|iret)/){print l; l=""}} END{print l}'
