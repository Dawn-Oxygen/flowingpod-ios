import json

def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)

# --- notices ---
notices = load('.workbuddy/tmp/fix_notices.json')['response']['body']['notices']
print('notices count', len(notices))
for n in notices[:4]:
    print('--- top:', {k: v for k, v in n.items() if k != 'notice'})
    raw = n.get('notice')
    try:
        parsed = json.loads(raw)
    except Exception as e:
        print('  notice not json:', raw[:200]); continue
    print('  notice keys:', list(parsed.keys()))
    for k, v in parsed.items():
        s = json.dumps(v, ensure_ascii=False)
        print('   ', k, ':', s[:400])

# --- private history ---
hist = load('.workbuddy/tmp/fix_history.json')['response']['body']
print('\nhistory keys', list(hist.keys()))
for m in hist['msgs'][:4]:
    print('--- msg keys', list(m.keys()))
    print('  from', (m.get('fromUser') or {}).get('userId'), (m.get('fromUser') or {}).get('nickname'), 'to', (m.get('toUser') or {}).get('userId'), 'time', m.get('time'), 'id', m.get('id'))
    raw = m.get('msg')
    print('  msg raw:', str(raw)[:600])
    try:
        parsed = json.loads(raw)
        print('  msg keys:', list(parsed.keys()))
        for k, v in parsed.items():
            print('    ', k, ':', json.dumps(v, ensure_ascii=False)[:300])
    except Exception as e:
        print('  parse fail', e)

# --- private sessions ---
sess = load('.workbuddy/tmp/fix_private.json')['response']['body']['msgs']
print('\nsessions count', len(sess))
for c in sess[:3]:
    print('--- conv keys', list(c.keys()))
    print('  user summary', c.get('user'))
    print('  fromUser', (c.get('fromUser') or {}).get('userId'), (c.get('fromUser') or {}).get('nickname'))
    print('  toUser', (c.get('toUser') or {}).get('userId'), (c.get('toUser') or {}).get('nickname'))
    print('  lastMsgTime', c.get('lastMsgTime'), 'newMsgCount', c.get('newMsgCount'), 'msgSenderType', c.get('msgSenderType'))
    print('  lastMsg raw', str(c.get('lastMsg'))[:500])

# --- event ---
ev = load('.workbuddy/tmp/fix_event.json')['response']['body']
print('\nevent body keys', list(ev.keys()))
events = ev.get('events') or ev.get('event') or []
print('events count', len(events))
if events:
    e = events[0]
    print('event keys', list(e.keys()))
    print('info', json.dumps(e.get('info'), ensure_ascii=False)[:600])
    for key in ('threadId', 'commentThreadId', 'id', 'eventId'):
        print(' ', key, e.get(key))
