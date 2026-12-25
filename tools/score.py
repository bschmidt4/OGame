# The trailer's score, made here from nothing but sums: 96 bpm, D minor with the game's own flat second.
import numpy as np, wave, sys
R=44100; BPM=96; B=60/BPM; BAR=4*B
rng=np.random.default_rng(7)
def seg(bars): return np.zeros((int((bars*BAR+4)*R),2))
def hz(m): return 440*2**((m-69)/12)
def put(mix,at,s,pan=0.0,g=1.0):
    i=int(at*R); 
    if i<0: s=s[-i:]; i=0
    s=s[:max(0,len(mix)-i)]
    mix[i:i+len(s),0]+=s*g*np.cos((pan+1)*np.pi/4)*1.2; mix[i:i+len(s),1]+=s*g*np.sin((pan+1)*np.pi/4)*1.2
def lp(x,fc,order=1):  # spectral low-pass: smooth, no phase
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(X/(1+(f/fc)**(2*order)),len(x))
def hp(x,fc):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/R); return np.fft.irfft(X*(f/fc)**2/(1+(f/fc)**2),len(x))
def env(n,a,r,hold=1.0):
    t=np.arange(n)/R; e=np.minimum(1,t/a); T=n/R; return e*np.minimum(1,np.maximum(0,(T-t))/r)
def strings(m,secs,g=1,att=.25,rel=.5,bright=2200,voices=7,trem=0):
    n=int((secs+rel)*R); t=np.arange(n)/R; y=np.zeros(n)
    for v in range(voices):
        f=hz(m)*2**(rng.normal(0,5)/1200); vib=1+0.0028*np.sin(2*np.pi*(5.1+rng.random())*t+rng.random()*6)*np.minimum(1,t/.6)
        ph=np.cumsum(f*vib)/R+rng.random(); s=2*(ph%1)-1
        # soften the edge so it does not alias
        y+=s
    y=lp(y,bright,1.2)/voices**.6
    if trem: y*=.62+.38*np.abs(np.sin(np.pi*trem*t))
    return y*env(n,att,rel)*g
def choir(m,secs,g=1,att=.7,rel=1.2,vowel=((620,90),(1100,110),(2600,160))):
    n=int((secs+rel)*R); t=np.arange(n)/R; y=np.zeros(n)
    for v in range(8):
        f=hz(m)*2**(rng.normal(0,9)/1200); vib=1+.005*np.sin(2*np.pi*(4.6+rng.random()*1.2)*t+rng.random()*6)*np.minimum(1,t/.9)
        ph=np.cumsum(f*vib)/R+rng.random(); y+=2*(ph%1)-1
    y+=rng.normal(0,.10,n)
    X=np.fft.rfft(y); fr=np.fft.rfftfreq(n,1/R); H=sum(a*np.exp(-((fr-c)/w)**2) for (c,w),a in zip(vowel,(1,.55,.22)))+.10*np.exp(-(fr/500)**2)
    return np.fft.irfft(X*H,n)*env(n,att,rel)*g*.8
def pluck(m,g=1,secs=2.6,dark=.35):  # a harp-ish string
    n=int(secs*R); t=np.arange(n)/R; f=hz(m); y=np.zeros(n)
    for k in range(1,14): 
        if f*k<9000: y+=np.sin(2*np.pi*f*k*(1+.0002*k*k)*t+k)*np.exp(-t*(1.3+dark*k))/k**1.15
    return y*np.minimum(1,t/.002)*g
def drum(f=52,g=1,fade=3.4,click=1.0,secs=1.8):
    n=int(secs*R); t=np.arange(n)/R
    y=np.sin(2*np.pi*(f*t+1.4*(1-np.exp(-t*26))))*np.exp(-t*fade)+.35*np.sin(2*np.pi*(f*1.59*t+.6*(1-np.exp(-t*30))))*np.exp(-t*fade*1.9)
    s=lp(rng.normal(0,1,n)*np.exp(-t*34),1800)*2.2*click
    return np.tanh((y+s)*1.5)*g
def stick(g=1): 
    n=int(.16*R); t=np.arange(n)/R; return hp(rng.normal(0,1,n),1400)*np.exp(-t*55)*g*.7
def anvil(g=1):
    n=int(2.2*R); t=np.arange(n)/R; return sum(np.sin(2*np.pi*f*t)*np.exp(-t*d) for f,d in ((523,3),(1187,4),(1731,5),(2874,7),(4110,9)))*g*.2+hp(rng.normal(0,1,n),2500)*np.exp(-t*80)*g*.4
def braam(m,secs,g=1):
    n=int((secs+.8)*R); t=np.arange(n)/R; y=np.zeros(n)
    for o,a in ((0,1),(7,.5),(12,.75),(-12,.9),(12.08,.6),(-.07,.9)):
        ph=np.cumsum(hz(m+o)*(1+.010*np.exp(-t*9)))/R; y+=(2*(ph%1)-1)*a
    out=lp(y,240)*1.4; hi=lp(y,1700); e=np.exp(-((t-.16)/.34)**2)+.22; y=out+hi*e
    return np.tanh(y*.8)*env(n,.03,.8)*np.exp(-t*.55)*g
def riser(secs,g=1):
    n=int(secs*R); t=np.arange(n)/R; k=t/secs; x=rng.normal(0,1,n); y=np.zeros(n); 
    for fc in np.geomspace(300,6000,9):
        b=hp(lp(x,fc*1.25),fc*.8); y+=b*np.exp(-((np.log(fc/300)/np.log(20)-k)/.16)**2)
    y+=np.sin(2*np.pi*np.cumsum(70*2**(k*2.6))/R)*.35*k
    return y*k**2.2*g
def reverse_cym(secs,g=1):
    n=int(secs*R); t=np.arange(n)/R; return hp(rng.normal(0,1,n),3500)*(t/secs)**3*g*.5
def boom(g=1):
    n=int(4.5*R); t=np.arange(n)/R; y=np.sin(2*np.pi*(34*t+2.4*(1-np.exp(-t*7))))*np.exp(-t*1.0)+lp(rng.normal(0,1,n),500)*np.exp(-t*7)*2.5
    return np.tanh(y*1.6)*g
def bell(m,g=1,secs=6):
    n=int(secs*R); t=np.arange(n)/R; f=hz(m); return sum(a*np.sin(2*np.pi*f*k*t)*np.exp(-t*d) for k,a,d in ((.5,.5,.5),(1,1,.7),(1.19,.5,.9),(1.5,.3,1.2),(2,.6,1.3),(2.74,.3,2),(3.76,.2,3)))*g*.4
def verb(x,secs=2.6,wet=.3,dark=3800):
    n=int(secs*R); t=np.arange(n)/R; out=x.copy(); L=len(x)+n
    for c in (0,1):
        ir=rng.normal(0,1,n)*np.exp(-t*6.9/secs); ir[:int(.012*R)]*=np.linspace(0,1,int(.012*R)); ir=lp(ir,dark); ir/=np.sqrt((ir**2).sum())
        w=np.fft.irfft(np.fft.rfft(x[:,c],L)*np.fft.rfft(ir,L),L)[:len(x)]; out[:,c]+=w*wet
    return out
def score():
    """bars: 0-1 cold open | 2-10 wonder | 11-15 building | 16-24 battle | 25-28 name"""
    T=30; pad=seg(T); hits=seg(T); melo=seg(T); at=lambda bar,beat=0: bar*BAR+beat*B
    # --- 0-1: he wakes
    put(pad,at(0),strings(26,2*BAR,.9,1.2,.1,500)); put(pad,at(0),strings(38,2*BAR,.45,1.5,.1,700))
    put(pad,at(0),strings(62,BAR,.10,1.0,.3,3000,trem=9),.4); put(pad,at(1),strings(63,BAR-B,.13,.4,.1,3200,trem=9),-.4)
    put(hits,at(0),drum(44,.8)); 
    for b in (1,2,2.5,3): put(hits,at(1,b-1),drum(46+b*2,.35+.12*b))
    put(hits,at(1,-1),riser(4*B,.34)); put(hits,at(1,3),boom(1.0)); put(hits,at(1,3),braam(26,2.0,.42))
    # --- 2-10: harp and strings, D dorian warming
    chords={2:(50,57,62,65),3:(48,55,60,64),4:(46,53,58,62),5:(53,57,60,65),6:(50,57,62,65),7:(48,55,60,64),8:(46,53,58,62),9:(43,55,58,62),10:(45,52,57,61)}
    for bar,ch in chords.items():
        lift=(bar-2)/8
        arp=[ch[0],ch[1],ch[2],ch[3],ch[2]+12,ch[3],ch[2],ch[1]]
        for i,m in enumerate(arp): put(melo,at(bar,i*.5),pluck(m+12,.20+.05*(i%4==0)),(-.5+i/7))
        for m in ch: put(pad,at(bar),strings(m,BAR,.10+.09*lift,.5,.7,1300+1500*lift),rng.uniform(-.5,.5))
        put(pad,at(bar),strings(ch[0]-12,BAR,.20+.12*lift,.3,.4,500))
        if bar>=6:
            for m in ch[1:]: put(pad,at(bar),choir(m+12,BAR,.10+.05*lift),rng.uniform(-.6,.6))
            put(hits,at(bar),drum(50,.45)); put(hits,at(bar,2.5),drum(60,.25,5))
    tune=[(2,0,3,69),(2,3,1,72),(3,0,2,67),(3,2,2,64),(4,0,3,65),(4,3,1,69),(5,0,4,72),(6,0,2,74),(6,2,1,77),(6,3,1,76),(7,0,3,72),(7,3,1,67),(8,0,2,70),(8,2,2,74),(9,0,1,74),(9,1,1,72),(9,2,2,70),(10,0,2,69),(10,2,2,73)]
    for bar,b,l,m in tune:
        g=.19 if bar<6 else .24
        put(melo,at(bar,b),strings(m,l*B,g,.12,.35,2600,5),-.15); 
        if bar>=6: put(melo,at(bar,b),strings(m+12,l*B,.10,.12,.35,3400,5),.3)
    put(hits,at(9),riser(2*BAR,.40)); 
    # --- 11-15: the pulse begins
    roots={11:38,12:38,13:34,14:36,15:33}
    fig=[0,0,7,0,8,7,0,3]
    def ost(bar,r,g,br):
        for k in range(8):
            put(pad,at(bar,k*.5),strings(r+fig[k]+(12 if k in (2,4,5,7) else 0),.40*B,g*(1.25 if k%4==0 else 1),.012,.05,br,5),-.25)
            put(pad,at(bar,k*.5+.25),strings(r+12,.18*B,g*.5,.010,.05,br,3),.35)
    for bar,r in roots.items():
        k=(bar-11)/4; ost(bar,r,.34+.08*k,1300+900*k)
        put(hits,at(bar),drum(48,.75)); put(hits,at(bar,1.5),drum(60,.4,5)); put(hits,at(bar,2),drum(54,.55,4)); put(hits,at(bar,3.5),drum(66,.4,6))
        for i in range(8): put(hits,at(bar,i*.5+.25),stick(.10+.06*k),.4)
        for m in (r+12,r+19,r+24,r+27): put(pad,at(bar),strings(m,BAR,.10,.3,.3,1700),rng.uniform(-.5,.5))
    for bar,b,l,m in ((11,0,3,74),(11,3,1,75),(12,0,4,74),(13,0,2,77),(13,2,2,74),(14,0,2,76),(14,2,2,79)): put(melo,at(bar,b),strings(m,l*B,.24,.08,.3,3200,6),.1); put(melo,at(bar,b),strings(m-12,l*B,.22,.08,.3,2400,6),-.2)
    # bar 15: the floor drops out
    put(hits,at(14,2),riser(BAR+2*B,.75)); put(hits,at(15),reverse_cym(BAR,.8))
    for i in range(16): put(hits,at(15,i*.25),drum(70+i*2,.12+.035*i,9,.6,.4),(-1)**i*.3)
    # --- 16-24: battle
    r2={16:38,17:39,18:38,19:34,20:38,21:39,22:36,23:37,24:38}
    for bar,r in r2.items():
        big=bar%2==0; ost(bar,r,.42,2600)
        put(hits,at(bar),drum(44,1.15,2.8)); put(hits,at(bar),braam(r-12 if r>36 else r,BAR*.8,.34 if big else .24))
        for b,f,g in ((1,58,.5),(1.5,52,.7),(2,48,.9),(2.75,60,.55),(3,56,.7),(3.5,64,.7)): put(hits,at(bar,b),drum(f,g,4.5),rng.uniform(-.35,.35))
        for i in range(16): put(hits,at(bar,i*.25),stick(.20 if i%4==2 else .10),.45)
        if big: put(hits,at(bar),anvil(.32),.3)
        put(hits,at(bar,2),anvil(.13),-.4)
        ch=(r+12,r+19,r+24,r+27 if bar not in (17,19,21,22) else r+28)
        for m in ch: put(pad,at(bar),strings(m,BAR,.16,.05,.2,2600),rng.uniform(-.5,.5)); put(pad,at(bar),choir(m+12,BAR*.95,.27,.08,.4),rng.uniform(-.7,.7))
        if bar==20: put(hits,at(20),boom(.8))
    for bar,b,l,m in ((16,0,2,74),(16,2,1,77),(16,3,1,75),(17,0,3,75),(17,3,1,74),(18,0,3,69),(18,3,1,72),(19,0,2,74),(19,2,2,70),(20,0,2,81),(20,2,1,82),(20,3,1,81),(21,0,2,79),(21,2,2,82),(22,0,2,79),(22,2,2,76),(23,0,4,73),(24,0,.9,74)):
        for o,g in ((0,.30),(-12,.30),(12,.12)): put(melo,at(bar,b),strings(m+o,l*B,g,.04,.18,3600,7),rng.uniform(-.3,.3))
    # the last bar of battle stops dead on its second beat
    # --- 25-: the name
    put(hits,at(25),boom(1.15)); put(hits,at(25),bell(50,.8)); 
    for m in (38,45,50,57,62,65,69): put(pad,at(25),strings(m,2.6*BAR,.13,.05,2.6,1700),rng.uniform(-.6,.6))
    for m in (62,65,69,74): put(pad,at(25),choir(m,2.5*BAR,.12,.6,2.6),rng.uniform(-.7,.7))
    for i,(b,m) in enumerate(((1,74),(2,77),(3,81),(5,79),(6,76),(7,74),(9,69))): put(melo,at(25,b),pluck(m,.34,3.5),-.3+.1*i)
    cut=int(at(24,2.0)*R); end=int(at(25)*R); g=np.ones(len(pad)); f=int(.05*R); g[cut:cut+f]=np.linspace(1,0,f); g[cut+f:end]=0
    g0=int(at(1,3.0)*R); g1=int(at(2)*R)
    for x in (pad,melo): x[g0:g0+f]*=np.linspace(1,0,f)[:,None]; x[g0+f:g1]=0
    pad*=g[:,None]; melo*=g[:,None]; hits2=hits*g[:,None]
    m=verb(pad,3.0,.34,3200)*.62+verb(melo,3.2,.42,4200)*.80+verb(hits2,2.0,.20,3000)*.62
    # a tail across the stop
    return m
if __name__=="__main__":
    m=score(); np.save(sys.argv[1],m.astype(np.float32)); p=np.abs(m).max(); print("peak",p,"secs",len(m)/R)
    for b in range(0,29): s=m[int(b*BAR*R):int((b+1)*BAR*R)]; print(b,round(20*np.log10(np.sqrt((s**2).mean())+1e-9),1),end=" | ")
