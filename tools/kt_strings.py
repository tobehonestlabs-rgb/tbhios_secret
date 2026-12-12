"""Extract the Android app's string tables (Kotlin data classes) into JSON."""
import re, sys, json, os
LANG = {'ENGLISH':'en','EN':'en','FRENCH':'fr','FR':'fr','SPANISH':'es','ES':'es','GERMAN':'de','DE':'de',
        'CHINESE':'zh','ZH':'zh','JAPANESE':'ja','JA':'ja','PORTUGUESE':'pt','PT':'pt','RUSSIAN':'ru','RU':'ru',
        'TAIWANESE':'tw','TW':'tw','POLISH':'pl','PL':'pl'}
TOK = re.compile(r'"""(.*?)"""|"((?:[^"\\\n]|\\.)*)"|//[^\n]*|/\*.*?\*/|([A-Za-z_][A-Za-z0-9_]*)|(\d+(?:\.\d+)?)|(\S)', re.S)
def unesc(s):
    out=[];i=0
    while i<len(s):
        c=s[i]
        if c=='\\' and i+1<len(s):
            n=s[i+1]; i+=2
            if n=='n': out.append('\n')
            elif n=='t': out.append('\t')
            elif n=='u': out.append(chr(int(s[i:i+4],16))); i+=4
            else: out.append(n)
        else: out.append(c); i+=1
    return ''.join(out)
def tokens(src):
    t=[]
    for m in TOK.finditer(src):
        if m.group(1) is not None: t.append(('str',m.group(1)))
        elif m.group(2) is not None:
            v=m.group(2)
            if re.search(r'\$\{|\$[A-Za-z_]', v): t.append(('tmpl',unesc(v)))
            else: t.append(('str',unesc(v)))
        elif m.group(3): t.append(('id',m.group(3)))
        elif m.group(4): t.append(('num',m.group(4)))
        elif m.group(5): t.append(('p',m.group(5)))
    return t
def fields_of(src, cls):
    m=re.search(r'data class '+cls+r'\s*\((.*?)\n\s*\)\s*(\{|$|\n)', src, re.S)
    body=m.group(1)
    body=re.sub(r'//[^\n]*','',body); body=re.sub(r'/\*.*?\*/','',body,flags=re.S)
    fields=[];defaults={}
    for fm in re.finditer(r'val\s+(\w+)\s*:\s*([\w<>, ]+?)\s*(?:=\s*("(?:[^"\\]|\\.)*"|[\w.]+))?\s*,?\s*(?=val|\Z)', body, re.S):
        fields.append((fm.group(1), fm.group(2).strip()))
        if fm.group(3) and fm.group(3).startswith('"'): defaults[fm.group(1)]=unesc(fm.group(3)[1:-1])
        elif fm.group(3): defaults[fm.group(1)]=('ref',fm.group(3))
    return fields, defaults
def parse_expr(t,i):
    """string concatenation or a reference; returns (value, i)"""
    parts=[]
    while True:
        k,v=t[i]
        if k in('str','tmpl'): parts.append(v); i+=1
        elif k=='id':
            ref=[v]; i+=1
            while t[i]==('p','.') and t[i+1][0]=='id': ref.append(t[i+1][1]); i+=2
            if t[i]==('p','('):  # function call, skip
                depth=0
                while True:
                    if t[i]==('p','('): depth+=1
                    elif t[i]==('p',')'):
                        depth-=1
                        if depth==0: i+=1; break
                    i+=1
                parts.append(('call','.'.join(ref)))
            else: parts.append(('ref','.'.join(ref)))
        else: break
        if t[i]==('p','+'): i+=1; continue
        break
    if len(parts)==1: return parts[0], i
    if all(isinstance(p,str) for p in parts): return ''.join(parts), i
    return ('concat',parts), i
def parse_call(t,i,fields):
    assert t[i]==('p','('); i+=1; args={}; pos=0
    while t[i]!=('p',')'):
        if t[i][0]=='id' and t[i+1]==('p','=') :
            name=t[i][1]; val,i=parse_expr(t,i+2)
        else:
            val,i=parse_expr(t,i); name=fields[pos][0]; pos+=1
        args[name]=val
        if t[i]==('p',','): i+=1
    return args, i+1
def extract(path, cls, all_fields):
    src=open(path).read(); t=tokens(src); out={}
    fields=all_fields[cls][0]
    for i in range(len(t)-1):
        if t[i]==('id',cls) and t[i+1]==('p','('):
            # find language label just before: "AppLanguage.X to" or "val X ="
            lang=None
            if t[i-1]==('id','to') and t[i-2][0]=='id': lang=LANG.get(t[i-2][1])
            elif t[i-1]==('p','=') and t[i-2][0]=='id': lang=LANG.get(t[i-2][1])
            if lang is None: continue
            args,_=parse_call(t,i+1,fields); out[lang]=args
    # val XX = EN.copy(...)
    for i in range(len(t)-5):
        if t[i]==('id','val') and t[i+1][0]=='id' and t[i+2]==('p','=') and t[i+3][0]=='id' and t[i+4]==('p','.') and t[i+5]==('id','copy'):
            lang=LANG.get(t[i+1][1]); base=LANG.get(t[i+3][1])
            if lang and base in out:
                args,_=parse_call(t,i+6,fields); merged=dict(out[base]); merged.update(args); out[lang]=merged
    return out
def maps(path):
    """`val NAME = mapOf(k to "v", ...)` where k is a string or AppLanguage.X"""
    src=open(path).read(); t=tokens(src); res={}
    for i in range(len(t)-4):
        if t[i]==('id','val') and t[i+1][0]=='id' and t[i+2]==('p','=') and t[i+3]==('id','mapOf') and t[i+4]==('p','('):
            name=t[i+1][1]; j=i+5; m={}
            while t[j]!=('p',')'):
                if t[j][0]=='str': key=t[j][1]; j+=1
                elif t[j]==('id','AppLanguage'): key=LANG[t[j+2][1]]; j+=3
                else: j+=1; continue
                assert t[j]==('id','to'),(name,t[j])
                val,j=parse_expr(t,j+1); m[key]=val
                if t[j]==('p',','): j+=1
            res[name]=m
    return res
if __name__=='__main__':
    d=sys.argv[1]; out={}
    srcs={'StringTable':'LanguageManager.kt','UiText':'UiText.kt','ChatStrings':'ChatStrings.kt','PaywallText':'PaywallText.kt','ShareTutorialStrings':'ShareTutorialStrings.kt'}
    all_fields={c:fields_of(open(os.path.join(d,f)).read(),c) for c,f in srcs.items()}
    for c,f in srcs.items():
        fl,df=all_fields[c]
        out[c]={'fields':fl,'defaults':df,'langs':extract(os.path.join(d,f),c,all_fields)}
        print(c,len(fl),'fields',{k:len(v) for k,v in out[c]['langs'].items()}, file=sys.stderr)
    out['_missing']=maps(os.path.join(d,'MissingTranslations.kt'))
    out['_uitext_maps']=maps(os.path.join(d,'UiText.kt'))
    json.dump(out,open(sys.argv[2],'w'),ensure_ascii=False,indent=1)
