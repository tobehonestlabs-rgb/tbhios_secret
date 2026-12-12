import json, sys, re
d=json.load(open(sys.argv[1])); out_json=sys.argv[2]; out_swift=sys.argv[3]
LANGS=['en','fr','es','de','zh','ja','pt','ru','tw','pl']
MISS={'de':'DE','pt':'PT','pl':'PL','zh':'ZH','tw':'TW','ja':'JA','ru':'RU','es':'ES','fr':'FR'}
TABLES=['ChatStrings','ShareTutorialStrings','PaywallText','UiText','StringTable']
def ios(v):
    v=v.replace('%s','%@')
    v=v.replace('Google Play','the App Store')  # iOS store wording
    return v
res={}
for lang in LANGS:
    res[lang]={}
    for c in TABLES:
        t=d[c]; fields=[f for f,ty in t['fields'] if ty=='String']
        base=dict((k,v) for k,v in t['defaults'].items() if isinstance(v,str))
        base.update({k:v for k,v in t['langs']['en'].items() if isinstance(v,str)})
        cur=dict(base); cur.update({k:v for k,v in t['langs'].get(lang,{}).items() if isinstance(v,str)})
        if c=='StringTable' and lang in MISS:
            for k,v in d['_missing'].get(MISS[lang],{}).items():
                if k in cur: cur[k]=v
        if c=='UiText':
            for mk,field in [('SENT_AT','sentAt'),('PHONE_LANGUAGE','phoneLanguage')]:
                if lang in d['_uitext_maps'][mk]: cur[field]=d['_uitext_maps'][mk][lang]
        missing=[f for f in fields if f not in cur]
        assert not missing,(c,lang,missing)
        res[lang][c]={f:ios(cur[f]) for f in fields}
json.dump(res,open(out_json,'w'),ensure_ascii=False,separators=(',',':'))

sw=['// Generated from the Android app\'s string tables by tools/gen_l10n.py. Do not edit by hand.','import Foundation','']
for c in TABLES:
    fields=d[c]['fields']
    sw.append(f'public struct {c} {{')
    for f,ty in fields:
        sw.append(f'    public let {f}: {ty if ty!="String" else "String"}')
    sw.append(f'    init(_ s: [String: String], lang: String, all: [String: [String: [String: String]]]) {{')
    for f,ty in fields:
        if ty=='String': sw.append(f'        {f} = s["{f}"] ?? ""')
        else: sw.append(f'        {f} = {ty}(all[lang]?["{ty}"] ?? [:], lang: lang, all: all)')
    sw.append('    }')
    sw.append('}')
    sw.append('')
open(out_swift,'w').write('\n'.join(sw))
print('ok', len(res['en']['StringTable']))
