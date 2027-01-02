import json

def show(path, label, max_items=2):
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    print('====', label, type(data).__name__)
    if isinstance(data, dict):
        print('keys:', list(data.keys()))
        for k, v in data.items():
            if isinstance(v, list) and v:
                print(f'  {k}: list[{len(v)}]')
                for item in v[:max_items]:
                    s = json.dumps(item, ensure_ascii=False)
                    print('   ', s[:1500])
            elif isinstance(v, dict):
                s = json.dumps(v, ensure_ascii=False)
                print(f'  {k}: dict ->', s[:800])
            else:
                print(f'  {k}:', repr(v)[:200])
    elif isinstance(data, list):
        print('len', len(data))
        for item in data[:max_items]:
            print(json.dumps(item, ensure_ascii=False)[:1500])

show('.workbuddy/tmp/fix_notices.json', 'notices')
show('.workbuddy/tmp/fix_history.json', 'private_history')
show('.workbuddy/tmp/fix_private.json', 'private_sessions')
