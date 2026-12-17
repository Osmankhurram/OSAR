#!/usr/bin/env python3
"""Resumable KIE exercise animation pipeline, with an explicit review-before-ship step.

Generate a shared neutral character reference, then a 10-second 720p loop for each
exercise. API credentials are read by assets_generate.py and never saved here.
Generation is paid; existing, failed, or ambiguous submissions are never retried.
"""
import argparse
import base64
import hashlib
import json
import subprocess
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

import assets_generate as base

MODEL = 'grok-imagine-video-1-5-preview'
REFERENCE = 'senior-neutral-poster-v1'
PREFIX = 'senior-'
REVISION = 2
MOVEMENTS = {
    'arm-raise': 'Starting with both arms resting by the thighs, slowly raise BOTH arms sideways together to shoulder height with softly bent elbows. Hold briefly, then slowly lower BOTH arms to the original resting position. The arms move in a wide lateral arc, never above shoulder height. Feet stay planted; body stays upright.',
    'march': 'Starting upright, slowly lift the left knee a modest amount, gently replace the left foot on the same spot, then lift the right knee a modest amount and replace the right foot. Two clear alternating steps in place. Small controlled steps, no high knees, no hopping, no travel.',
    'weight-shift': 'Starting upright with both feet hip-width apart and flat on the ground, gently move the pelvis and body weight a small distance left, return to center, then shift a small distance right and return to center. BOTH FEET remain flat, still, and in contact with the floor throughout. No steps, lifting, crossing, or large leaning.',
    'side-step': 'Starting upright with feet hip-width apart, take one small step sideways to the left, bring the right foot toward it while maintaining a comfortable gap, then step to the right and bring the left foot back to its original position. Slow step-together-return sequence. Feet never cross. Small deliberate steps with softly flexed knees and level hips.',
    'mini-squat': 'Starting upright with feet hip-width apart, slowly bend the knees and hips just a little into a SHALLOW MINI SQUAT, pause, then slowly return to the original standing position. Knee bend stays small, about 20 degrees. Both heels stay on the ground; knees point forward; chest stays lifted. No deep squat, bouncing, or jumping.',
    'heel-raise': 'Starting upright with feet hip-width apart, slowly lift BOTH heels a small distance off the floor while the balls of both feet and all toes remain firmly on the ground. Pause, then slowly lower BOTH heels to the floor. Knees remain softly straight and body upright. One gentle calf raise, no hopping, no toe lifting, no walking.',
}

def name(exercise):
    return f'senior-{exercise}-video-v{REVISION}'

def submit(state, task_name, inputs, estimated_credits, model=MODEL, destination=None):
    if task_name in state['tasks']:
        print(task_name, 'already recorded; no duplicate submission')
        return
    balance = float(base.api('chat/credit'))
    if balance < estimated_credits:
        print(f'{task_name}: needs about {estimated_credits:g} credits; {balance:g} available. No job submitted.')
        return
    task = {'model': model, 'input': inputs,
            'destination': destination or f'assets/generation/senior/{task_name}.mp4',
            'state': 'submitting', 'qaStatus': 'pending-review',
            'submittedAt': datetime.now(timezone.utc).isoformat()}
    state['tasks'][task_name] = task
    # Persist before the chargeable request. A timeout is ambiguous, so never
    # blindly repeat it; reconcile the provider dashboard before a revision.
    base.save(state)
    try:
        data = base.api('jobs/createTask', {'model': model, 'input': inputs})
        task.update(taskId=data['taskId'], state='submitted')
    except Exception as error:
        task.update(state='submission-unconfirmed', submissionError=type(error).__name__)
        base.save(state)
        raise
    base.save(state)
    print(task_name, 'submitted', task['taskId'])

def poll(state):
    for task_name, task in state['tasks'].items():
        if not task_name.startswith(PREFIX) or not task.get('taskId'):
            continue
        target = base.ROOT / task['destination']
        if task.get('state') == 'fail' or (task.get('state') == 'success' and target.exists()):
            continue
        result = base.api('jobs/recordInfo?' + urllib.parse.urlencode({'taskId': task['taskId']}))
        for field in ('state', 'creditsConsumed', 'costTime', 'failCode', 'failMsg'):
            if field in result:
                task[field] = result[field]
        if task.get('state') == 'success':
            task['resultUrls'] = json.loads(result['resultJson']).get('resultUrls', [])
            if task['resultUrls']:
                url = task['resultUrls'][0]
                if not url.startswith('https://'):
                    raise RuntimeError('Refusing non-HTTPS output URL')
                with urllib.request.urlopen(url, timeout=90) as response:
                    content = response.read()
                target.parent.mkdir(parents=True, exist_ok=True)
                temporary = target.with_suffix(target.suffix + '.download')
                temporary.write_bytes(content)
                temporary.replace(target)
                task['sha256'] = hashlib.sha256(content).hexdigest()
        base.save(state)
        print(task_name, task.get('state'), task.get('failMsg') or '')

def upload_file(path, mime):
    data = path.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    payload = {'base64Data': 'data:' + mime + ';base64,' + base64.b64encode(data).decode(),
               'uploadPath': 'comboflow/exercise-references',
               'fileName': f'{path.stem}-{digest[:12]}{path.suffix}'}
    request = urllib.request.Request('https://kieai.redpandaai.co/api/file-base64-upload',
        data=json.dumps(payload).encode(),
        headers={'Authorization': 'Bearer ' + base.key(), 'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=90) as response:
        result = json.load(response)
    if result.get('code') != 200 or not result.get('success'):
        raise RuntimeError('KIE file upload failed: ' + str(result.get('msg')))
    uploaded = result['data']
    if not uploaded['downloadUrl'].startswith('https://'):
        raise RuntimeError('Refusing non-HTTPS reference URL')
    return uploaded, digest

def upload_reference(state):
    reference = state['tasks'].get(REFERENCE, {})
    source = base.ROOT / reference.get('destination', 'missing')
    if not source.is_file():
        raise SystemExit('Shared neutral reference has not completed. Run poll first.')
    prepared = source.with_name('neutral-reference-16x9.png')
    subprocess.run(['swift', str(base.ROOT / 'scripts/assets_prepare_reference.swift'),
                    str(source), str(prepared)], check=True)
    uploaded, digest = upload_file(prepared, 'image/png')
    state['seniorPreparedReference'] = {
        'localPath': str(prepared.relative_to(base.ROOT)), 'sha256': digest,
        'downloadUrl': uploaded['downloadUrl'],
        'uploadedAt': datetime.now(timezone.utc).isoformat(),
        'expiresAt': (datetime.now(timezone.utc) + timedelta(hours=23)).isoformat(),
        'preparation': 'Native 16:9 padding; original figure preserved with head/foot safety margins',
    }
    base.save(state)
    print('Uploaded prepared 16:9 reference; refresh with prepare-reference after 23 hours.')

def main():
    global REVISION
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['credit', 'prepare-reference', 'prepare-keyframes', 'videos', 'motion-videos', 'keyframe-videos', 'poll', 'review', 'accept'])
    parser.add_argument('--exercise', choices=[*MOVEMENTS, 'all'], default='arm-raise')
    parser.add_argument('--review-note', help='Required with accept; record the actual visual review.')
    parser.add_argument('--poster-time', type=float, default=2, help='Reviewed frame time for the bundled poster.')
    parser.add_argument('--revision', type=int, default=2, help='Deliberate new version; old tasks and raw outputs are retained.')
    args = parser.parse_args()
    if args.revision < 1:
        parser.error('--revision must be positive')
    REVISION = args.revision
    state = base.load()
    exercises = list(MOVEMENTS) if args.exercise == 'all' else [args.exercise]
    if args.action == 'credit':
        print('Remaining KIE credits:', base.api('chat/credit'))
    elif args.action == 'poll':
        poll(state)
    elif args.action == 'prepare-reference':
        upload_reference(state)
    elif args.action == 'prepare-keyframes':
        reference = state.get('seniorPreparedReference', {})
        if not reference.get('downloadUrl') or datetime.fromisoformat(reference['expiresAt']) <= datetime.now(timezone.utc):
            raise SystemExit('Run prepare-reference first.')
        for exercise in exercises:
            conditioning = state.get('seniorKeyframes', {}).get(exercise)
            if not conditioning:
                continue
            for source in conditioning['sources'].values():
                uploaded, digest = upload_file(base.ROOT / source['localPath'], 'image/png')
                if digest != source['sha256']:
                    raise SystemExit('Conditioning pose changed; visually review it before submitting a new video.')
                source['url'] = uploaded['downloadUrl']
            roles = ['left', 'neutral', 'right', 'neutral'] if exercise == 'weight-shift' else ['wide', 'together', 'wide', 'neutral']
            conditioning['keyframes'] = [
                {'url': reference['downloadUrl'] if role == 'neutral' else conditioning['sources'][role]['url'], 'timestamp_s': (index + 1) * 2}
                for index, role in enumerate(roles)]
            conditioning['expiresAt'] = (datetime.now(timezone.utc) + timedelta(hours=23)).isoformat()
            base.save(state)
            print(exercise, 'conditioning upload refreshed')
    elif args.action in ('videos', 'motion-videos', 'keyframe-videos'):
        reference = state.get('seniorPreparedReference', {})
        if not reference.get('downloadUrl') or datetime.fromisoformat(reference['expiresAt']) <= datetime.now(timezone.utc):
            raise SystemExit('Run prepare-reference first to upload a fresh full-body 16:9 reference.')
        for exercise in exercises:
            if args.action == 'keyframe-videos':
                conditioning = state.get('seniorKeyframes', {}).get(exercise)
                if not conditioning or conditioning.get('qaStatus') != 'accepted-pose-review':
                    print(exercise, 'has no reviewed conditioning poses')
                    continue
                if not conditioning.get('expiresAt') or datetime.fromisoformat(conditioning['expiresAt']) <= datetime.now(timezone.utc):
                    print(exercise, 'conditioning expired; run prepare-keyframes first')
                    continue
                submit(state, name(exercise), {
                    'prompt': 'Animate the identical character in the exact warm ivory studio. Follow the supplied time-stamped pose keyframes accurately with natural continuous motion between them. ' + conditioning['motionPrompt'] + ' Preserve the reference camera position and full-body framing, exact clothing and proportions. Feet are always separated and never cross. Keep the supporting shoe at its fixed floor location during every step. No camera movement, extra movements, body morphing, jumps, text, objects, scene cuts, or speech. Start and finish in the neutral standing pose. Calm smooth movement with gentle easing.',
                    'image_urls': [reference['downloadUrl']],
                    'loop_url': reference['downloadUrl'],
                    'keyframes': conditioning['keyframes'],
                    'aspect_ratio': '16:9', 'resolution': '720p', 'duration': 10,
                    'enable_audio': False,
                }, 45)
                continue
            if args.action == 'motion-videos':
                if exercise not in ('weight-shift', 'side-step', 'mini-squat'):
                    print(exercise, 'does not need a motion-controlled correction')
                    continue
                if name(exercise) in state['tasks']:
                    print(name(exercise), 'already recorded; no duplicate submission')
                    continue
                duration = 6 if exercise == 'mini-squat' else 8
                if float(base.api('chat/credit')) < duration * 20.2:
                    print(exercise, 'insufficient balance for motion-controlled generation')
                    continue
                source = base.ROOT / f'assets/rigged/{exercise}.mp4'
                uploaded, digest = upload_file(source, 'video/mp4')
                submit(state, name(exercise), {
                    'prompt': 'Use the original clothed character and warm ivory studio in the reference image. Transfer the exact gentle full-body movement, planted foot locations, joint timing, and comfortable range from the motion reference video. ' + MOVEMENTS[exercise] + ' Preserve the fixed camera, full-body framing, proportions and soft studio light. Smooth natural movement. No camera movement, scene cuts, additional steps, extra limbs, objects, text or logos.',
                    'input_urls': [reference['downloadUrl']],
                    'video_urls': [uploaded['downloadUrl']],
                    'mode': '1080p', 'character_orientation': 'video',
                }, duration * 20.2, model='kling-2.6/motion-control')
                if name(exercise) in state['tasks']:
                    state['tasks'][name(exercise)]['motionSource'] = {
                        'localPath': str(source.relative_to(base.ROOT)), 'sha256': digest,
                        'durationSeconds': duration, 'downloadUrl': uploaded['downloadUrl'],
                    }
                    base.save(state)
                continue
            submit(state, name(exercise), {
                'prompt': 'Animate the original adult 3D character from @image1 in a calm, clear exercise demonstration. ' + MOVEMENTS[exercise] + ' Complete exactly one slow controlled cycle over 10 seconds, starting and ending in the same comfortable neutral standing pose. Natural continuous human movement with smooth ease in and ease out; no sudden jerks or mechanical joint snapping. Preserve the same character, clothing, full-body proportions, lighting, warm ivory seamless studio, and soft grounded contact shadow. Camera remains perfectly locked at waist height; full body including head, hands, and shoes stays in frame. No camera movement, scene cuts, text, objects, logos, change of clothing, extra limbs, or talking. Silent educational 3D character animation.',
                'image_urls': [reference['downloadUrl']],
                'loop_url': reference['downloadUrl'],
                'aspect_ratio': '16:9', 'resolution': '720p', 'duration': 10,
                'enable_audio': False,
            }, 45)
    elif args.action in ('review', 'accept'):
        if args.action == 'accept' and not args.review_note:
            raise SystemExit('accept requires --review-note after inspecting the actual motion.')
        for exercise in exercises:
            task = state['tasks'].get(name(exercise), {})
            source = base.ROOT / task.get('destination', 'missing')
            if task.get('state') != 'success' or not source.is_file():
                print(exercise, 'has no completed video to review')
                continue
            if args.action == 'review':
                subprocess.run(['swift', str(base.ROOT / 'scripts/assets_inspect.swift'), str(source),
                                str(base.ROOT / f'assets/generation/senior/review-{exercise}-v{REVISION}')], check=True)
            else:
                subprocess.run(['swift', str(base.ROOT / 'scripts/assets_prepare_video.swift'), str(source),
                                str(base.MEDIA / exercise), str(args.poster_time)], check=True)
                shipped_video = f'ios/ComboFlow/Resources/Media/{exercise}.mp4'
                for previous_name, previous in state['tasks'].items():
                    if previous_name != name(exercise) and previous.get('shippedVideo') == shipped_video and previous.get('qaStatus') == 'accepted-visual-review':
                        previous.update(qaStatus='superseded', supersededBy=name(exercise))
                task.update(qaStatus='accepted-visual-review', qaReason=args.review_note,
                            professionalReview='Required before public release',
                            shippedVideo=shipped_video,
                            shippedPoster=f'ios/ComboFlow/Resources/Media/{exercise}.png')
                task['shippedSHA256'] = hashlib.sha256((base.MEDIA / f'{exercise}.mp4').read_bytes()).hexdigest()
                task['posterSHA256'] = hashlib.sha256((base.MEDIA / f'{exercise}.png').read_bytes()).hexdigest()
                task['posterTimeSeconds'] = args.poster_time
                base.save(state)
                print(exercise, 'published to app Media after review')

if __name__ == '__main__':
    main()
