#!/usr/bin/env bash

# Temporary image path
IMG_TMP="/tmp/translate_image.png"

# 1. Kill any existing stuck screen grabber instances immediately
pkill -x slurp
pkill -x grim

# 2. Sleek Dark Dimming (No white glare)
# -b '#000000aa': Dims the background with a soft 66% black overlay
# -c '#ff007f': Gives the selection box a sleek neon pink/red thin border
# -s '#00000000': Makes the inside of your selection 100% clear and transparent (anti-dim)
grim -g "$(slurp -b '#000000aa' -c '#ff007f' -s '#00000000')" "$IMG_TMP"

# Exit instantly if selection was cancelled
if [ ! -f "$IMG_TMP" ]; then
    exit 0
fi

# 3. Extract text using language packs
TEXT=$(tesseract "$IMG_TMP" stdout -l eng+jpn+kor+chi_sim+chi_tra+hin 2>/dev/null | tr '\n' ' ' | sed 's/^[ \t]*//;s/[ \t]*$//')

# 4. Unfreeze the desktop instantly
rm -f "$IMG_TMP"

# 5. Safety block: Clean out obvious symbol gibberish caused by Furigana layouts
CLEANED_TEXT=$(echo "$TEXT" | tr -cd '[:alnum:][:space:]\p{Hiragana}\p{Katakana}\p{Han}')

if [ -z "$CLEANED_TEXT" ] || [ ${#CLEANED_TEXT} -lt 2 ]; then
    notify-send "Translator Error" "OCR layout failed. (Furigana/small text layout distortion detected)"
    exit 0
fi

# 6. Fetch translation seamlessly over the web API
TRANSLATION=$(curl -s -A "Mozilla/5.0" "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=en&dt=t&q=$(echo "$CLEANED_TEXT" | jq -sRr @uri)" | jq -r '.[0][][0]' | tr -d '\n')

# 7. Push to system clipboard and trigger notification
echo "$TRANSLATION" | wl-copy
notify-send "Translation" "$TRANSLATION"
