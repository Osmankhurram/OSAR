#!/usr/bin/env python3
"""Resumable KIE art pipeline. No API key is included in generated artifacts.

`python3 scripts/assets_generate.py images` submits missing Nano Banana 2 tasks.
`python3 scripts/assets_generate.py poll` polls once and downloads completed work.
`python3 scripts/assets_generate.py videos` submits missing Kling tasks from posters.
No automatic retries of paid submissions; task IDs persist immediately.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import urllib.parse
import urllib.request
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / 'assets/generation/tasks.json'
MEDIA = ROOT / 'ios/ComboFlow/Resources/Media'
STYLE = ('Original premium 3D sports training illustration, one adult athletic faceless mannequin, '
         'smooth matte golden yellow head and torso, anatomically plausible athletic build, '
         'black boxing gloves, black fitted athletic shorts, black ankle-high boxing shoes. '
         'No facial features, no hair, no logos, no lettering, no watermarks. '
         'Full body including both feet, centered with generous margin, on a near-black charcoal '
         'studio floor with subtle circular yellow floor marking and soft shadows. '
         'Three-quarter camera at waist height, fixed orthographic-like 70mm camera, '
         'yellow rim light, strong soft studio lighting, minimal high-end fitness app aesthetic. '
         'Two arms, two legs, physically coherent joints. Black and warm yellow palette only. ')
POSES = {
    'jab': 'Orthodox left-lead boxing stance. A clean straight left jab at its extension, right glove protects the cheek, chin gently tucked, left foot forward and right heel light. Do not lock the elbow.',
    'cross': 'Orthodox left-lead boxing stance. A clean straight right cross at its extension, left glove protects the cheek, rear right heel rotates outward and hips turn with shoulders, chin gently tucked. Do not lock the elbow.',
    'hook': 'Orthodox left-lead boxing stance. A compact lead left hook with left elbow bent roughly 90 degrees, left fist at cheek height, right glove at right cheek, torso rotates naturally, knees soft.',
    'one-two': 'Orthodox left-lead boxing stance, alert balanced high guard at the beginning of a jab-cross combination; both gloves protect cheeks, left foot forward, knees soft. Body faces diagonally toward camera left.',
    'one-two-hook': 'Orthodox left-lead boxing stance, balanced high guard at the beginning of a jab-cross-left-hook combination; both gloves protect cheeks, left foot forward, knees soft. Body faces diagonally toward camera right.',
    'slip-cross': 'Orthodox left-lead boxing stance, small defensive slip to the boxer right: head gently off the center line, knees slightly bent, both gloves protect cheeks. Left foot forward, balanced stance, spine neutral.',
}
MOVEMENTS = {
    'jab': 'Return the extended left glove to the left cheek. Then demonstrate exactly one smooth left jab: left glove travels straight forward, right glove stays at cheek, shoulder protects chin; left glove returns along the same line to high guard.',
    'cross': 'Return the extended right glove to the right cheek. Then demonstrate exactly one straight right cross: rear heel pivots, hip and shoulder turn together, right glove travels straight forward, left glove stays at cheek. Return to balanced high guard.',
    'hook': 'Return the left glove to high guard. Then demonstrate one compact lead left hook: gently pivot lead foot and turn hips and torso, left elbow remains bent about 90 degrees, fist travels horizontally at cheek height. Right glove stays at cheek. Return to balanced high guard.',
    'one-two': 'From high guard demonstrate exactly one jab-cross combination: first extend the left glove straight as a jab and retract it to cheek; then rotate rear heel, hip and shoulder and extend a straight right cross while left glove guards cheek; return right glove to high guard. Clear distinct left-then-right sequence.',
    'one-two-hook': 'From high guard demonstrate exactly one left jab, right cross, left hook combination. Left straight jab then retract. Right straight cross with hip rotation then retract. Compact left hook with elbow bent and torso rotation. Return to high guard. Three distinct smooth movements in that order.',
    'slip-cross': 'From the small slip to the boxer right, return briefly to balanced high guard. Make one small slip to boxer right by bending knees gently with neutral spine, then throw a straight right cross with hip and rear-foot rotation. Left glove guards cheek. Return to high guard.',
}

def key():
    result = os.environ.get('KIE_API_KEY') or os.environ.get('KeiAPI')
    if result:
        return result
    for line in (ROOT / '.env').read_text().splitlines():
        if '=' in line:
            name, value = line.split('=', 1)
            if name.strip() in ('KIE_API_KEY', 'KeiAPI'):
                return value.strip().strip('\"').strip("'")
    raise SystemExit('Set KIE_API_KEY in the local environment or .env.')

def api(path, payload=None):
    request = urllib.request.Request('https://api.kie.ai/api/v1/' + path,
        data=json.dumps(payload).encode() if payload is not None else None,
        headers={'Authorization': 'Bearer ' + key(), 'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        result = json.load(response)
    if result.get('code') != 200:
        raise RuntimeError('KIE code %s: %s' % (result.get('code'), result.get('msg')))
    return result['data']

def load():
    return json.loads(STATE.read_text()) if STATE.exists() else {'created': datetime.now(timezone.utc).isoformat(), 'tasks': {}}

def save(state):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    temporary = STATE.with_suffix('.tmp')
    temporary.write_text(json.dumps(state, indent=2) + '\n')
    temporary.replace(STATE)

def submit(state, name, model, inputs, destination):
    if name in state['tasks']:
        print(name, 'already submitted; no duplicate charge')
        return
    data = api('jobs/createTask', {'model': model, 'input': inputs})
    state['tasks'][name] = {'taskId': data['taskId'], 'model': model, 'input': inputs,
                            'destination': destination, 'state': 'submitted'}
    save(state)
    print(name, 'submitted', data['taskId'])

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['credit', 'images', 'poll', 'videos'])
    args = parser.parse_args()
    state = load()
    if args.action == 'credit':
        print('Remaining credits:', api('chat/credit'))
    if args.action == 'images':
        for name, pose in POSES.items():
            submit(state, name + '-poster', 'nano-banana-2', {
                'prompt': STYLE + pose, 'aspect_ratio': '16:9', 'resolution': '1K',
                'output_format': 'jpg', 'image_input': []},
                'ios/ComboFlow/Resources/Media/' + name + '.jpg')
        submit(state, 'store-background', 'nano-banana-2', {
            'prompt': 'Premium fitness app campaign background. Vertical 9:16 composition, near-black charcoal studio with a subtle golden-yellow illuminated ring on the floor at the bottom and abstract smooth yellow motion ribbons curving along the right edge. Large clean empty dark area across the upper two thirds for actual app screenshots and headings added later. Cinematic soft light, tactile matte 3D materials, elegant minimal editorial sports campaign. Black and warm yellow only. No text, no phone, no person, no logo, no watermark.',
            'aspect_ratio': '9:16', 'resolution': '2K', 'output_format': 'png', 'image_input': []}, 'assets/store/nano-banana-2-background.png')
        submit(state, 'app-icon', 'nano-banana-2', {
            'prompt': 'An original highly legible minimalist iOS app icon for a boxing technique training app called Combo Flow. Do not write any text. Edge-to-edge rich golden-yellow square background. In its center a single bold black geometric symbol: three connected forward motion chevrons that together trace a compact dynamic punch sequence in an open circular flow. The mark suggests repeat, precision and progression. Flat vector-like solid black silhouette, heavy geometric shapes, precise spacing, beautifully balanced, rounded corners on the strokes. Icon mark occupies central 60 percent; generous padding. No border, no rounded app tile corners, no mockup, no gradient, no shadows, no letters, no numbers, no glove drawing, no watermark. Exactly two colors, golden yellow and near-black. Square 1024 design.',
            'aspect_ratio': '1:1', 'resolution': '1K', 'output_format': 'png', 'image_input': []}, 'assets/store/app-icon-generated.png')
    if args.action == 'poll':
        for name, task in state['tasks'].items():
            target = ROOT / task['destination']
            if target.exists() and task.get('state') == 'success':
                continue
            result = api('jobs/recordInfo?' + urllib.parse.urlencode({'taskId': task['taskId']}))
            task['state'] = result.get('state', 'unknown')
            for field in ('creditsConsumed', 'costTime', 'failCode', 'failMsg'):
                if field in result:
                    task[field] = result[field]
            if task['state'] == 'success':
                outputs = json.loads(result['resultJson'])
                task['resultUrls'] = outputs.get('resultUrls', [])
                if task['resultUrls']:
                    url = task['resultUrls'][0]
                    if not url.startswith('https://'):
                        raise RuntimeError('Refusing non-HTTPS media URL')
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with urllib.request.urlopen(url, timeout=90) as response:
                        content = response.read()
                    target.write_bytes(content)
                    task['sha256'] = hashlib.sha256(content).hexdigest()
                    print(name, 'downloaded', len(content), 'bytes')
            else:
                print(name, task['state'], task.get('failMsg', ''))
            save(state)
    if args.action == 'videos':
        for name, movement in MOVEMENTS.items():
            poster = state['tasks'].get(name + '-poster', {})
            if not poster.get('resultUrls'):
                print(name, 'waiting for poster')
                continue
            submit(state, name + '-video', 'kling/v2-5-turbo-image-to-video-pro', {
                'prompt': 'Locked off camera. The exact original yellow faceless mannequin with black gloves and shorts in the supplied image performs a slow controlled boxing technique demonstration in place. ' + movement + ' Maintain plausible human anatomy and grounded feet. Smooth deliberate movement, no aggressive impact, no opponent, no bag, no camera motion, no scene cuts. Five second educational 3D animation. Preserve the same character, lighting, and black background. Full body remains visible throughout.',
                'image_url': poster['resultUrls'][0], 'duration': '5',
                'negative_prompt': 'camera movement, cuts, text, logos, extra limbs, extra fingers, distorted anatomy, falling, fighting another person, hyperextended elbows, changing gloves, teleportation, jump cuts',
                'cfg_scale': 0.6}, 'ios/ComboFlow/Resources/Media/' + name + '.mp4')

if __name__ == '__main__':
    main()
