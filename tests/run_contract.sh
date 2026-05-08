#!/bin/bash
# SimpleMD contract — structural + user-path gates.
set -u
APP="/Applications/SimpleMD.app"
BIN="$APP/Contents/MacOS/SimpleMD"
BUNDLE_ID="com.kupermann.simplemd"
SAMPLE="/Users/mkupermann/code/simplemd/tests/sample.md"
PASS=0; FAIL=0
ck() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  [PASS] $n"; PASS=$((PASS+1)); else echo "  [FAIL] $n"; FAIL=$((FAIL+1)); fi; }

echo "=== STRUCTURAL ==="

# 1. Bundle exists, arm64
ck "01 bundle exists" test -d "$APP"
ck "01 bundle is arm64" sh -c "lipo -archs '$BIN' | grep -q arm64"

# 2. No quarantine, app launchable
ck "02 no quarantine xattr" sh -c "! xattr -p com.apple.quarantine '$APP' 2>/dev/null"

# 3. --render produces correct HTML for all expected tags
"$BIN" --render "$SAMPLE" --out /tmp/sm_out.html >/dev/null 2>&1
for tag in "<h1>" "<h2>" "<h3>" "<h4>" "<h5>" "<h6>" "<code>" "<ul>" "<ol>" "<strong>" "<em>" "<del>" "<a " "<hr>" "<blockquote>" "<table>" '<input type="checkbox"'; do
    ck "03 render contains $tag" grep -q "$tag" /tmp/sm_out.html
done

# 4. duti default handler
ck "04 duti md"       sh -c "duti -x md       | grep -q SimpleMD"
ck "04 duti markdown" sh -c "duti -x markdown | grep -q SimpleMD"

# 5. Info.plist
ck "05 plist md ext"      sh -c "plutil -extract CFBundleDocumentTypes json -o - '$APP/Contents/Info.plist' | grep -q '\"md\"'"
ck "05 plist LSUIElement" sh -c "[[ \"\$(plutil -extract LSUIElement raw -o - '$APP/Contents/Info.plist')\" == 'true' ]]"

# 6. SMAppService registration
ck "06 sfltool dumpbtm has bundle id" sh -c "sfltool dumpbtm 2>/dev/null | grep -q '$BUNDLE_ID'"

# 7. Selftest modes still pass
ck "08 selftest-statusitem" sh -c "'$BIN' --selftest-statusitem 2>&1 | grep -q 'statusitem=ok'"
echo "# Clip" | pbcopy
"$BIN" --render-clipboard --out /tmp/sm_clip.html >/dev/null 2>&1
ck "09 render-clipboard" grep -q "<h1>Clip</h1>" /tmp/sm_clip.html
ck "10 selftest-window split"   sh -c "'$BIN' --selftest-window 2>&1 | grep -q 'split=ok'"
ck "10 selftest-window editor"  sh -c "'$BIN' --selftest-window 2>&1 | grep -q 'editor=ok'"
ck "10 selftest-window preview" sh -c "'$BIN' --selftest-window 2>&1 | grep -q 'preview=ok'"

# 11. apply-format — original 11
check_fmt() {
    local fmt="$1" inp="$2" rng="$3" expected="$4"
    local got
    got=$("$BIN" --apply-format "$fmt" --in "$inp" --range "$rng" --out - 2>/dev/null)
    if [[ "$got" == "$expected" ]]; then echo "  [PASS] 11 fmt $fmt"; PASS=$((PASS+1)); else
        echo "  [FAIL] 11 fmt $fmt — got '$got' expected '$expected'"; FAIL=$((FAIL+1)); fi
}
check_fmt bold      "foo"   "0-3" "**foo**"
check_fmt italic    "foo"   "0-3" "*foo*"
check_fmt code      "foo"   "0-3" "\`foo\`"
check_fmt link      "foo"   "0-3" "[foo](url)"
check_fmt h1        "title" "0-5" "# title"
check_fmt h2        "title" "0-5" "## title"
check_fmt h3        "title" "0-5" "### title"
ul_got=$("$BIN" --apply-format ul --in $'a\nb' --range "0-3" --out -)
[[ "$ul_got" == $'- a\n- b' ]] && { echo "  [PASS] 11 fmt ul"; PASS=$((PASS+1)); } || { echo "  [FAIL] 11 fmt ul"; FAIL=$((FAIL+1)); }
ol_got=$("$BIN" --apply-format ol --in $'a\nb' --range "0-3" --out -)
[[ "$ol_got" == $'1. a\n2. b' ]] && { echo "  [PASS] 11 fmt ol"; PASS=$((PASS+1)); } || { echo "  [FAIL] 11 fmt ol"; FAIL=$((FAIL+1)); }
check_fmt quote "x" "0-1" "> x"
cb_got=$("$BIN" --apply-format codeblock --in "code" --range "0-4" --out -)
[[ "$cb_got" == $'```\ncode\n```' ]] && { echo "  [PASS] 11 fmt codeblock"; PASS=$((PASS+1)); } || { echo "  [FAIL] 11 fmt codeblock"; FAIL=$((FAIL+1)); }

# 11b. apply-format — new 8
check_fmt strikethrough "foo"   "0-3" "~~foo~~"
check_fmt image         "foo"   "0-3" "![foo](url)"
check_fmt h4            "title" "0-5" "#### title"
check_fmt h5            "title" "0-5" "##### title"
check_fmt h6            "title" "0-5" "###### title"
check_fmt taskList      "foo"   "0-3" "- [ ] foo"
hr_got=$("$BIN" --apply-format hr --in "foo" --range "0-3" --out -)
[[ "$hr_got" == $'---\nfoo' ]] && { echo "  [PASS] 11 fmt hr"; PASS=$((PASS+1)); } || { echo "  [FAIL] 11 fmt hr — got '$hr_got'"; FAIL=$((FAIL+1)); }
tbl_got=$("$BIN" --apply-format table --in "" --range "0-0" --out -)
[[ "$tbl_got" == "| Column 1 | Column 2 |"* ]] && { echo "  [PASS] 11 fmt table"; PASS=$((PASS+1)); } || { echo "  [FAIL] 11 fmt table — got '$tbl_got'"; FAIL=$((FAIL+1)); }

# 12. menu has all 19 with the right shortcuts
EXPECTED_MENU='Format(19) bold=⌘B italic=⌘I strikethrough=⌘⇧X code=⌘⇧C link=⌘K image=⌘⇧I h1=⌘1 h2=⌘2 h3=⌘3 h4=⌘4 h5=⌘5 h6=⌘6 ul=⌘⇧8 ol=⌘⇧7 taskList=⌘⇧L quote=⌘⇧B codeblock=⌘⇧K hr=⌘⇧- table=⌘⌥T'
ck "12 selftest-menu exact" sh -c "'$BIN' --selftest-menu 2>&1 | grep -q '${EXPECTED_MENU}'"

# 13. save round-trip
echo "# Roundtrip" > /tmp/sm_rt.md
"$BIN" --selftest-save --input /tmp/sm_rt.md --append " edited" --out /tmp/sm_rt-after.md >/dev/null 2>&1
ck "13 save round-trip" sh -c '[ "$(cat /tmp/sm_rt-after.md)" = "# Roundtrip edited" ]'

# 14. otool clean
ck "14 otool zero non-system deps" sh -c "! otool -L '$BIN' | tail -n +2 | grep -vE '^\s+/(System|usr)/' | grep ."

# 15. Find / Replace menu wired
"$BIN" --selftest-find > /tmp/sm_find.out 2>&1
ck "15 find menu present"        sh -c "grep -q 'find=ok' /tmp/sm_find.out"
ck "15 find shortcut ⌘F"         sh -c "grep -q 'find_shortcut=ok' /tmp/sm_find.out"
ck "15 replace shortcut ⌘⌥F"     sh -c "grep -q 'replace_shortcut=ok' /tmp/sm_find.out"

# 16. Right-click context menu has all 19 formats + Find + File + Render Clipboard
"$BIN" --selftest-contextmenu > /tmp/sm_ctx.out 2>&1
ck "16 ctx menu ok"              sh -c "grep -q 'ctx=ok' /tmp/sm_ctx.out"
ck "16 ctx 19 format items"      sh -c "grep -q 'format=19' /tmp/sm_ctx.out"
ck "16 ctx 5 find items"         sh -c "grep -q 'find=5' /tmp/sm_ctx.out"
ck "16 ctx 5 file items"         sh -c "grep -q 'file=5' /tmp/sm_ctx.out"
ck "16 ctx clipboard item"       sh -c "grep -q 'clipboard=ok' /tmp/sm_ctx.out"
ck "16 ctx format targets bound" sh -c "grep -q 'format_targets=ok' /tmp/sm_ctx.out"

# 17. DOCX export — write a real .docx and verify the bytes
DOCX=/tmp/sm_export.docx
rm -f "$DOCX"
"$BIN" --export-docx --input "$SAMPLE" --out "$DOCX" >/dev/null 2>&1
ck "17 docx file exists"            test -s "$DOCX"
ck "17 docx is OOXML (file magic)"  sh -c "file '$DOCX' | grep -q 'Microsoft Word 2007+'"
ck "17 docx contains document.xml"  sh -c "unzip -l '$DOCX' | grep -q 'word/document.xml'"
ck "17 docx contains styles.xml"    sh -c "unzip -l '$DOCX' | grep -q 'word/styles.xml'"
ck "17 docx contains numbering.xml" sh -c "unzip -l '$DOCX' | grep -q 'word/numbering.xml'"
ck "17 docx contains rels"          sh -c "unzip -l '$DOCX' | grep -q 'word/_rels/document.xml.rels'"
DOCXBODY=$(unzip -p "$DOCX" word/document.xml)
ck "17 docx h1 present"             sh -c "echo '$DOCXBODY' | grep -q 'pStyle w:val=\"Heading1\"'"
ck "17 docx h6 present"             sh -c "echo '$DOCXBODY' | grep -q 'pStyle w:val=\"Heading6\"'"
ck "17 docx bold present"           sh -c "echo '$DOCXBODY' | grep -q '<w:b/>'"
ck "17 docx italic present"         sh -c "echo '$DOCXBODY' | grep -q '<w:i/>'"
ck "17 docx strike present"         sh -c "echo '$DOCXBODY' | grep -q '<w:strike/>'"
ck "17 docx hyperlink present"      sh -c "echo '$DOCXBODY' | grep -q '<w:hyperlink'"
ck "17 docx code style present"     sh -c "echo '$DOCXBODY' | grep -q 'pStyle w:val=\"Code\"'"
ck "17 docx quote style present"    sh -c "echo '$DOCXBODY' | grep -q 'pStyle w:val=\"Quote\"'"
ck "17 docx list style present"     sh -c "echo '$DOCXBODY' | grep -q 'pStyle w:val=\"ListParagraph\"'"
ck "17 docx ul numId=1 present"     sh -c "echo '$DOCXBODY' | grep -q 'numId w:val=\"1\"'"
ck "17 docx ol numId=2 present"     sh -c "echo '$DOCXBODY' | grep -q 'numId w:val=\"2\"'"
ck "17 docx checkbox glyph present" sh -c "unzip -p '$DOCX' word/document.xml | grep -q '☑\\|☐'"
ck "17 docx table present"          sh -c "echo '$DOCXBODY' | grep -q '<w:tbl>'"
ck "17 docx hr border present"      sh -c "echo '$DOCXBODY' | grep -q '<w:pBdr>'"
ck "17 docx hyperlink rel present"  sh -c "unzip -p '$DOCX' word/_rels/document.xml.rels | grep -q 'TargetMode=\"External\"'"

echo
echo "=== USER-PATH (open the file the way Finder does) ==="
LOG=~/Library/Logs/SimpleMD/simplemd.log
killall SimpleMD 2>/dev/null; sleep 1
mkdir -p "$(dirname "$LOG")"
> "$LOG"
open "$APP"
sleep 2
open "$SAMPLE"
sleep 4
ck "16 user-path: openFile fired"        sh -c "grep -q 'openFile url=' '$LOG'"
ck "16 user-path: file content loaded"   sh -c "grep -qE 'load read [1-9][0-9]* chars' '$LOG'"
ck "16 user-path: renderPreview body>0"  sh -c "grep -qE 'renderPreview source.count=[1-9][0-9]* body.count=[1-9][0-9]*' '$LOG'"
ck "16 user-path: window visible"        sh -c "grep 'openFile shown' '$LOG' | grep -q 'windowVisible=true'"
ck "16 user-path: WKWebView didFinish"   sh -c "grep -q 'WKWebView didFinish' '$LOG'"

echo
echo "=== Result: $PASS passed, $FAIL failed ==="
exit $FAIL
