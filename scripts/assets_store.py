#!/usr/bin/env python3
"""Compose App Store artwork from real screenshots and the requested Nano Banana 2 background.

Example: python3 scripts/assets_store.py --screen home=path/to/home.png --screen library=path/to/library.png
Never invents UI, results, or performance metrics. Requires Pillow.
"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SIZE = (1320, 2868)
YELLOW = '#F7CA2B'
COPY = {
    'home': ('MAKE EVERY', 'REP COUNT.', 'A little practice. A better next rep.'),
    'library': ('CHOOSE YOUR', 'NEXT MOVE.', 'Single punches. Connected combinations.'),
    'preview': ('SEE IT.', 'THEN DO IT.', 'Watch the movement. Find your rhythm.'),
    'camera': ('STEP IN.', 'FOCUS UP.', 'Practice with on-device movement feedback.'),
    'history': ('YOUR PRACTICE.', 'YOUR PROGRESS.', 'Keep the cues that move you forward.'),
    'paywall': ('FIND YOUR', 'TRAINING RHYTHM.', 'Choose the plan that fits your practice.'),
}

def font(size, bold=False):
    choices = ['/System/Library/Fonts/Supplemental/Arial Bold.ttf' if bold else '/System/Library/Fonts/Supplemental/Arial.ttf',
               '/System/Library/Fonts/SFNS.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']
    for path in choices:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default(size=size)

def fitted(draw, text, start, max_width, bold=False):
    size = start
    while size > 24:
        chosen = font(size, bold)
        if draw.textbbox((0, 0), text, font=chosen)[2] <= max_width:
            return chosen
        size -= 1
    return font(size, bold)

def cover(image, dimensions):
    ratio = max(dimensions[0] / image.width, dimensions[1] / image.height)
    image = image.resize((round(image.width * ratio), round(image.height * ratio)), Image.Resampling.LANCZOS)
    left = (image.width - dimensions[0]) // 2
    top = (image.height - dimensions[1]) // 2
    return image.crop((left, top, left + dimensions[0], top + dimensions[1]))

def compose(role, screenshot, output, export_size=SIZE):
    background = Image.open(ROOT / 'assets/store/nano-banana-2-background.png').convert('RGB')
    canvas = cover(background, SIZE).convert('RGBA')
    overlay = Image.new('RGBA', SIZE, (0, 0, 0, 0))
    overlay_draw = ImageDraw.Draw(overlay)
    overlay_draw.rectangle((0, 0, SIZE[0], 660), fill=(8, 9, 8, 145))
    canvas = Image.alpha_composite(canvas, overlay)
    draw = ImageDraw.Draw(canvas)
    icon = Image.open(ROOT / 'ios/ComboFlow/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png').convert('RGBA').resize((64, 64), Image.Resampling.LANCZOS)
    icon_mask = Image.new('L', (64, 64)); ImageDraw.Draw(icon_mask).rounded_rectangle((0, 0, 63, 63), radius=14, fill=255)
    canvas.paste(icon, (78, 108), icon_mask)
    draw.text((163, 118), 'COMBO FLOW', font=font(38, True), fill=YELLOW)
    first, second, subtitle = COPY[role]
    draw.text((78, 235), first, font=fitted(draw, first, 115, 1160, True), fill='#F4F3EA')
    draw.text((78, 365), second, font=fitted(draw, second, 115, 1160, True), fill=YELLOW)
    draw.text((82, 530), subtitle, font=fitted(draw, subtitle, 42, 1150), fill='#D3D2C9')

    screen = Image.open(screenshot).convert('RGB')
    if screen.width >= screen.height:
        raise ValueError('Use an actual portrait iPhone screenshot: ' + str(screenshot))
    screen_height = 1950
    screen_width = round(screen.width * screen_height / screen.height)
    if screen_width > 1050:
        screen_width = 1050
        screen_height = round(screen.height * screen_width / screen.width)
    screen = screen.resize((screen_width, screen_height), Image.Resampling.LANCZOS)
    x = (SIZE[0] - screen_width) // 2
    y = 715
    shadow = Image.new('RGBA', SIZE)
    ImageDraw.Draw(shadow).rounded_rectangle((x - 15, y - 10, x + screen_width + 15, y + screen_height + 20), radius=112, fill=(0, 0, 0, 210))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(25)))
    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle((x - 12, y - 12, x + screen_width + 12, y + screen_height + 12), radius=105, fill='#35372E', outline='#7C7A61', width=3)
    mask = Image.new('L', (screen_width, screen_height))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, screen_width - 1, screen_height - 1), radius=94, fill=255)
    canvas.paste(screen, (x, y), mask)
    draw = ImageDraw.Draw(canvas)
    footer = 'TRAIN.  REVIEW.  REPEAT.'
    chosen = font(31, True)
    width = draw.textbbox((0, 0), footer, font=chosen)[2]
    draw.text(((SIZE[0] - width) / 2, 2765), footer, font=chosen, fill='#DBD9CC')
    output.parent.mkdir(parents=True, exist_ok=True)
    final = canvas.convert('RGB')
    if export_size != SIZE:
        final = final.resize(export_size, Image.Resampling.LANCZOS)
    final.save(output, optimize=True)
    print(output)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--screen', action='append', required=True, help='role=actual-screenshot-path; roles: ' + ', '.join(COPY))
    parser.add_argument('--output', type=Path, default=ROOT / 'assets/store/app-store')
    parser.add_argument('--size', default='1320x2868', choices=['1320x2868', '1206x2622'], help='App Store screenshot export size')
    args = parser.parse_args()
    for index, entry in enumerate(args.screen, 1):
        role, path = entry.split('=', 1)
        if role not in COPY:
            raise ValueError('Unknown screenshot role: ' + role)
        export_size = tuple(map(int, args.size.split('x')))
        compose(role, Path(path), args.output / f'{index:02d}-{role}-{args.size}.png', export_size)

if __name__ == '__main__':
    main()
