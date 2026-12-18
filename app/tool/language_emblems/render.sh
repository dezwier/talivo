#!/bin/zsh
# The emblems of the ancient and fictional languages (assets/languages/<code>.png), drawn as SVG.
# Renders each SVG here to a 384x255 PNG on a transparent ground with Chrome, into assets/languages/.
#   tool/language_emblems/render.sh            all of them
#   tool/language_emblems/render.sh hv.svg     one
set -e
here=${0:A:h}
assets=$here/../../assets/languages
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
tmp=$(mktemp -d)
cd $here
(( $# )) || set -- *.svg
for svg in "$@"; do
  code=${svg:t:r}
  print -r -- "<!doctype html><html><head><style>html,body{margin:0;background:transparent;overflow:hidden}svg{display:block}</style></head><body>$(<$svg)</body></html>" > $tmp/$code.html
  "$chrome" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 \
    --force-device-scale-factor=1 --window-size=384,255 --screenshot=$assets/$code.png file://$tmp/$code.html >/dev/null 2>&1
  echo "$code.png"
done
rm -rf $tmp
