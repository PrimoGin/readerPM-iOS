import random,subprocess,sys
bad=0; rc={}
for n in range(400):
    random.seed(n); d=bytearray(open(random.choice(['a0.ts','hevc.ts','mp3.ts','ads.ts']),'rb').read()[:random.randint(1000,400000)])
    for _ in range(random.choice([5,50,500,5000])): d[random.randrange(len(d))]=random.randrange(256) if random.random()<.7 else random.choice([0,1,255,0x47])
    if n%4==0:
        i=random.randrange(len(d)); d=d[:i]+d[i+random.randint(1,5000):]
    open('f.ts','wb').write(d)
    r=subprocess.run(['./t','f.ts','-','f.mp4'],capture_output=True,text=True,timeout=60)
    rc[r.stdout.strip()]=rc.get(r.stdout.strip(),0)+1
    if 'rror' in r.stderr: bad+=1; print(n,r.stderr[:600]); 
    if bad>3: break
print(rc,'lỗi bộ nhớ:',bad)
