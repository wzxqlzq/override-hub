"""Only the Smart template's OpenAi filter may change. Never consume proxy credentials from telemetry."""
import hashlib
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path
import yaml

HERE=Path(__file__).resolve().parent
MIN=4
NAME='💬 OpenAi'
FILE='ACL4SSR_smart.yaml'
SESSION='https://chatgpt.com/api/auth/session'


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def group(d):
    g,=[g for g in d['proxy-groups'] if g['name']==NAME]
    check(g['type']=='smart' and g.get('include-all') is True and
          g.get('empty-fallback')=='REJECT' and g.get('strategy')=='sticky-sessions' and
          g['url']==SESSION and str(g['expected-status'])=='200' and not g.get('use') and
          not g.get('proxies'), 'unexpected OpenAi group')
    return g


def expression(names):
    check(MIN<=len(names)<=200 and len(set(names))==len(names),'invalid whitelist size')
    for n in names:
        check(isinstance(n,str) and 1<=len(n)<=160 and not re.search(r'[\x00-\x1f\x7f]',n)
              and '备用' not in n, 'invalid name')
    # Escape only actual regex operators, including the separator in subscription names.
    literal=lambda n:re.sub(r'([\\.^$|?*+(){}\[\]])', r'\\\1',n)
    return '^('+'|'.join(literal(n) for n in names)+')$'


def render(src,names):
    text=src.decode()
    doc=yaml.safe_load(text)
    g=group(doc)
    pat=expression(names)
    g['filter']=pat
    start=text.index('  - name: '+NAME+'\n')
    end=text.find('\n  - name:',start+1)
    if end<0:
        end=len(text)
    block,count=re.subn(r'(?m)^    filter: .+$',lambda m:"    filter: '"+pat.replace("'","''")+"'",text[start:end])
    out=(text[:start]+block+text[end:]).encode()
    check(count==1 and yaml.safe_load(out)==doc,'unexpected template difference')
    return out


def digest(p):
    return hashlib.sha256('\0'.join(str(p[k]) for k in ('name','type','server','port')).encode()).hexdigest()[:32]


def choose(report,profile,now):
    check(0<=now-report['ts']<=180 and -20<=now-report['slot']<=900,'stale report')
    rows=report['rows']
    check(isinstance(rows,dict) and MIN<=len(rows)<=200,'bad sample population')
    selected=[]
    nmatched=0
    for p in profile['proxies']:
        stats=rows.get(digest(p))
        if stats is None:
            continue
        nmatched+=1
        a,b,c,d,e,h=stats
        check(all(type(v) is int for v in stats) and 0<=c<=b<=a<=288 and a<=d<=864 and
              b<=e<=d and -1<=h<=10, 'invalid counters')
        if (a>=274 and d>=821 and b*100<=2*a and e*1000<=35*d and c<=2 and h>=9):
            selected.append(p['name'])
    check(nmatched>=len(rows)*0.80, 'too many unrecognized endpoints')
    print('Monitored=%d matching=%d qualified=%d minimum=%d'%(len(rows),nmatched,len(selected),MIN),flush=True)
    pat=expression(selected)
    check([p['name'] for p in profile['proxies'] if re.fullmatch(pat,p['name'])]==selected,'unexpected membership')
    return selected


def verified(packet,pub):
    size=packet[0]
    check(60<=size<=80 and size+1<len(packet)<=24576,'invalid packet size')
    body=packet[size+1:]
    with tempfile.NamedTemporaryFile() as f:
        f.write(packet[1:size+1]);f.flush()
        r=subprocess.run(['openssl','dgst','-sha256','-verify',str(pub),'-signature',f.name],
                         input=body,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=4)
    check(r.returncode==0,'signature rejected')
    return json.loads(body)


def receive(ip,source,port,seconds):
    # The ephemeral receiver runs unprivileged. Only a bounded datagram reaches the verifier.
    finish=time.monotonic()+seconds
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as sock:
        sock.bind((ip,port))
        while time.monotonic()<finish:
            sock.settimeout(max(0.01,finish-time.monotonic()))
            packet,addr=sock.recvfrom(24577)
            if addr[0]==source and 80<len(packet)<=24576:
                sys.stdout.buffer.write(packet)
                return
    raise TimeoutError()


def fetch(url):
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self,*args):
            return None
    opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),NoRedirect)
    with opener.open(url,timeout=45) as r:
        raw=r.read(2**21)
        check(r.status==200 and 0<len(raw)<2**21,'invalid profile response')
    d=yaml.safe_load(raw)
    group(d)
    return d


def run():
    import fcntl
    sys.path.insert(0,str(HERE.parent))
    import sync
    conf=json.loads((HERE/'site.json').read_bytes())
    if sys.argv[1]=='listen':
        import inspect
        source='import socket,time,sys\n'+inspect.getsource(receive)+'\nreceive(sys.argv[1],sys.argv[2],int(sys.argv[3]),140)\n'
        cmd=[sys.executable,'-I','-S','-c',source,conf['bind'],conf['source'],str(conf['port'])]
        packet=subprocess.check_output(cmd,timeout=146,stderr=subprocess.DEVNULL,
                                       cwd='/',user=65534,group=65534,extra_groups=[])
    elif sys.argv[1]=='preview':
        packet=(HERE/'preview.bin').read_bytes()
    else:
        raise ValueError('unknown command')
    report=verified(packet,HERE/'verify.pem')
    check(abs(time.time()-report['ts'])<180,'expired packet')
    live=fetch(conf['profile'])
    names=choose(report,live,time.time())
    check(os.path.ismount('/mnt/nvme') and not sync.ROOT.is_symlink(),'volume missing')
    with open(sync.BASE/'sync.lock','a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        cur=sync.ROOT/'current'
        meta=json.loads((cur/'source.json').read_bytes())
        data={f:(cur/f).read_bytes() for f in (*sync.FILES,FILE)}
        for f,v in data.items():
            check(hashlib.sha256(v).hexdigest()==meta['sha256'][f],'release drift')
        check(group(live)==group(yaml.safe_load(data[FILE])),'stale Smart endpoint')
        data[FILE]=render(data[FILE],names)
        check(report['ts']>meta.get('quality_ts',0),'duplicate report')
        print('Selected',json.dumps(names,ensure_ascii=False),flush=True)
        if sys.argv[1]=='preview':
            with tempfile.TemporaryDirectory(dir=sync.ROOT) as tmp:
                path=Path(tmp)
                path.chmod(0o755)
                for k,v in data.items():
                    (path/k).write_bytes(v);(path/k).chmod(0o644)
                sync.validate(path)
            return
        prior=os.readlink(cur)
        sync.publish(data,meta['commit'],meta['home_template_sha256'],names,report['ts'])
        current=os.readlink(cur)
        try:
            out=fetch(conf['profile'])
            check(group(out)['filter']==expression(names),'new filter not visible')
            check([p['name'] for p in out['proxies'] if re.fullmatch(expression(names),p['name'])]==names,
                  'membership drift')
            group(out)['filter']=group(live)['filter']
            check(all(out[k]==live[k] for k in ('rules','rule-providers','proxy-groups')),'unexpected policy change')
        except Exception:
            if current!=prior:
                sync.point('current',prior)
            raise
        print('Verified live VPN-Smart',len(names),'selected, other policy unchanged')


if __name__=='__main__':
    os.umask(0o077)
    try:
        run()
    except Exception as exc:
        print('Quality run stopped:',str(exc) if type(exc)==ValueError else type(exc).__name__,file=sys.stderr)
        sys.exit(1)
