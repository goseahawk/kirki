#!/bin/bash
# Draws a few landscapes, for the sample photos in the pictures on the GitHub
# page (see pictures.sh):
#   bash tests/session/scenery.sh FOLDER
out=${1:?scenery.sh FOLDER}
W=1600 H=1000

# ridge SEED BASE HEIGHT ROUGH COLOR: a range of hills (ROUGH 0: dunes, 1: rocks)
ridge() {
    awk -v seed="$1" -v base="$2" -v high="$3" -v rough="$4" -v fill="$5" -v W=$W -v H=$H 'BEGIN {
        srand(seed)
        for (k = 1; k <= 7; k++) {
            a[k] = (rand() * 0.6 + 0.7) / (k < 3 ? k : k ^ (2.1 - rough))
            f[k] = k * (0.8 + rand() * 0.5)
            p[k] = rand() * 6.283
        }
        # (rocks: the middle of each stretch goes up or down by chance, less and less)
        n = 129
        m[0] = rand() - 0.5
        m[n - 1] = rand() - 0.5
        size = 1
        for (d = n - 1; d > 1; d /= 2) {
            for (i = d / 2; i < n; i += d) m[i] = (m[i - d / 2] + m[i + d / 2]) / 2 + (rand() - 0.5) * size
            size *= 0.54
        }
        path = "M0 " H
        for (i = 0; i < n; i++) {
            s = 0
            for (k = 1; k <= (rough > 0 ? 7 : 3); k++) s += a[k] * sin(f[k] * i / n * 6.283 + p[k])
            path = path sprintf(" L%.1f %.1f", i * W / (n - 1), base - high * (s * (1 - rough) * 0.42 + m[i] * rough * 1.25))
        }
        printf "<path fill=\"%s\" d=\"%s L%d %d Z\"/>\n", fill, path, W, H
    }'
}

# trees SEED BASE SIZE COLOR: firs along a line
trees() {
    awk -v seed="$1" -v base="$2" -v size="$3" -v fill="$4" -v W=$W -v H=$H 'BEGIN {
        srand(seed)
        printf "<path fill=\"%s\" d=\"M0 %d H%d V%d H0 Z ", fill, base + size * 0.1, W, H
        for (x = -size * 0.2; x < W + size; x += size * (0.16 + rand() * 0.2)) {
            h = size * (0.55 + rand() * 0.6)
            w = h * 0.17
            top = base + size * 0.16 - h
            printf "M%.0f %.0f ", x, top
            for (t = 1; t <= 6; t++) printf "L%.1f %.1f L%.1f %.1f ", x + w * t / 6 * 1.15, top + h * t / 6, x + w * t / 6 * 0.62, top + h * t / 6 - h * 0.012
            for (t = 6; t >= 1; t--) printf "L%.1f %.1f L%.1f %.1f ", x - w * t / 6 * 0.62, top + h * t / 6 - h * 0.012, x - w * t / 6 * 1.15, top + h * t / 6
            printf "Z "
        }
        print "\"/>"
    }'
}

# stars SEED NUMBER
stars() {
    awk -v seed="$1" -v n="$2" -v W=$W 'BEGIN {
        srand(seed)
        while (n--) printf "<circle cx=\"%d\" cy=\"%d\" r=\"%.1f\" fill=\"#fff\" opacity=\"%.2f\"/>\n", rand() * W, rand() * 620, 0.7 + rand() * 1.5, 0.25 + rand() * 0.7
    }'
}

# glitter SEED NUMBER TOP COLOR WIDTH SPREAD MOST LEAST: light on water, wider and
# fainter to the front, around the middle or (SPREAD 0) anywhere
glitter() {
    awk -v seed="$1" -v n="$2" -v top="$3" -v fill="$4" -v wide="$5" -v spread="$6" -v most="$7" -v least="$8" -v W=$W 'BEGIN {
        srand(seed)
        for (i = 0; i < n; i++) {
            t = i / n
            w = (0.25 + rand()) * wide * (0.4 + t)
            x = spread ? W / 2 - w / 2 + (rand() - 0.5) * spread * (0.2 + t) : rand() * W - 60
            printf "<rect x=\"%d\" y=\"%d\" width=\"%d\" height=\"%.1f\" rx=\"3\" fill=\"%s\" opacity=\"%.2f\"/>\n", x, top + t ^ 1.4 * 370, w, 2 + t * 5, fill, most - t * (most - least)
        }
    }'
}

# fade NAME STOP:COLOR...: from top to bottom
fade() {
    local stop
    printf '<linearGradient id="%s" x1="0" y1="0" x2="0" y2="1">' "$1"
    for stop in "${@:2}"; do printf '<stop offset="%s" stop-color="%s"/>' "${stop%%:*}" "${stop#*:}"; done
    echo '</linearGradient>'
}
# glow NAME COLOR STRENGTH: around the sun
glow() { printf '<radialGradient id="%s"><stop offset="0" stop-color="%s" stop-opacity="%s"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient>\n' "$1" "$2" "$3" "$2"; }
# haze NAME COLOR STRENGTH, and fog TOP HEIGHT NAME, which puts it there
haze() { printf '<linearGradient id="%s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="%s" stop-opacity="0"/><stop offset=".72" stop-color="%s" stop-opacity="%s"/><stop offset="1" stop-color="%s" stop-opacity="0"/></linearGradient>\n' "$1" "$2" "$2" "$3" "$2"; }
fog() { printf '<rect y="%s" width="%s" height="%s" fill="url(#%s)"/>\n' "$1" $W "$2" "$3"; }
paper() { fog "${2:-0}" "$H" "$1"; }
# disc X Y RADIUS FILL, cloud X Y WIDTH HEIGHT FILL [ANGLE]
disc() { printf '<circle cx="%s" cy="%s" r="%s" fill="%s"/>\n' "$@"; }
cloud() { printf '<ellipse cx="%s" cy="%s" rx="%s" ry="%s" fill="%s" transform="rotate(%s %s %s)"/>\n' "$1" "$2" "$3" "$4" "$5" "${6:-0}" "$1" "$2"; }

# picture NAME: from what comes in
picture() {
    { printf '<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s">\n' $W $H; cat; echo '</svg>'; } |
        rsvg-convert -o "$out/$1.png"
}

mkdir -p "$out" || exit 1
{
    fade sky 0:#5b4a86 .35:#a8729d .6:#f0a58f .78:#ffd9a8; glow sun '#fff1cf' .95; haze h '#f7b79a' .55
    paper sky; disc 1050 560 330 'url(#sun)'; disc 1050 560 62 '#fff6e0'
    ridge 4 640 190 .8 '#c98a9c'; fog 560 200 h; ridge 11 720 210 .8 '#96648f'; fog 660 200 h
    ridge 7 800 180 .7 '#69487c'; ridge 23 890 150 .5 '#432f5e'; ridge 5 960 90 .3 '#2a1f42'
} | picture Sunrise &
{
    fade sky 0:#f3c89b .5:#f7dcb6 1:#fbe9cf; glow sun '#ffffff' .9
    paper sky; disc 420 250 260 'url(#sun)'; disc 420 250 48 '#fffaf0'
    ridge 31 470 120 0 '#e6b07c'; ridge 14 570 170 0 '#d99a63'; ridge 45 690 190 0 '#c47f4b'
    ridge 3 820 170 0 '#a5633a'; ridge 19 950 130 0 '#7f482c'
} | picture Dunes &
{
    fade sky 0:#050b1e .45:#0d2038 .75:#173a4e; glow green '#63f2b4' .55; glow violet '#a675ff' .5
    paper sky; stars 8 190
    cloud 560 330 620 120 'url(#green)' -14; cloud 1050 250 640 105 'url(#green)' 9; cloud 860 180 720 150 'url(#violet)' -6
    ridge 9 730 190 .85 '#12293b'; ridge 16 820 150 .8 '#0c1d2c'; trees 4 905 120 '#060f19'
} | picture Aurora &
{
    fade sky 0:#7fb2d9 .5:#bfdcea .75:#eaf3f1; fade water 0:#a7c9d8 .34:#2e5871; haze h '#e4f0f2' .7
    paper sky; ridge 21 520 260 .9 '#93b1c6'; fog 420 260 h; ridge 27 600 230 .9 '#6d92ad'; fog 520 200 h; ridge 6 660 160 .8 '#47718f'
    paper water 660; glitter 5 70 672 '#e8f4f6' 260 0 .28 .12; trees 12 985 170 '#17303d'
} | picture Fjord &
{
    fade sky 0:#c9d8d3 .6:#e9efe9; haze h '#dfe8e3' .85
    paper sky; trees 1 470 210 '#b4c8c0'; fog 330 240 h; trees 2 610 260 '#8caaa0'; fog 480 260 h
    trees 3 760 330 '#587d74'; fog 660 260 h; trees 6 960 430 '#223f3b'
} | picture Forest &
{
    fade sky 0:#0c1230 .5:#26306a .85:#5a5aa0; glow moon '#f4f1ff' .55
    paper sky; stars 21 150; disc 1160 250 260 'url(#moon)'; disc 1160 250 74 '#f6f2e6'
    disc 1184 232 12 '#e2dccb'; disc 1140 270 17 '#e6e0d0'; disc 1170 285 8 '#e2dccb'
    ridge 33 640 160 .5 '#3d4585'; ridge 38 740 150 .4 '#2a3068'; ridge 42 850 130 .3 '#1a1f4a'; ridge 47 940 80 .2 '#10132f'
} | picture Moonlight &
{
    fade sky 0:#ff9d6c .4:#ffbf86 .62:#ffe0ae; fade water 0:#f2a878 .2:#b56a78 .4:#4f3c66; glow sun '#fff6da' .95
    paper sky; disc 800 560 360 'url(#sun)'; disc 800 560 86 '#fff8e6'
    paper water 600; glitter 9 80 606 '#fff2d2' 330 520 .55 .17
    echo '<path fill="#8d5a70" d="M-10 603 C 60 560 120 520 190 508 C 250 498 300 540 350 556 C 400 572 440 592 520 603 Z"/>'
    echo '<path fill="#74485f" d="M-10 603 C 40 590 90 560 150 566 C 220 574 260 596 330 603 Z"/>'
} | picture Coast &
{
    fade sky 0:#6fb7e6 .55:#cfeaf6; glow white '#ffffff' .95
    paper sky; cloud 380 230 230 60 'url(#white)'; cloud 500 200 180 66 'url(#white)'; cloud 1180 310 280 60 'url(#white)'; cloud 1060 280 170 60 'url(#white)'
    ridge 61 560 140 .6 '#9cc7c4'; ridge 63 650 130 .1 '#8cc07e'; ridge 66 760 140 0 '#66a85a'; ridge 71 880 120 0 '#478a45'; ridge 74 970 60 0 '#2f6a37'
} | picture Meadow &
wait
