// Runs in WebKit's isolated client world on music.youtube.com only.
(async () => {
    'use strict';
    const $ = (s, root=document) => root?.querySelector(s);
    const all = (s, root=document) => [...(root?.querySelectorAll(s) ?? [])];
    const native = (op, value) => window.webkit.messageHandlers.riff.postMessage({op,value});
    const html = document.documentElement;
    const init = await native('load');
    const data = JSON.parse(init.collection);
    data.recent ||= [];
    data.favorites ||= [];
    const save = () => native('store', JSON.stringify(data));
    const validID = id => typeof id === 'string' && /^[a-zA-Z0-9_-]{11}$/.test(id);
    const icons = {
        home:'M3 10 12 3 21 10V20Q21 21 20 21H15V14H9V21H4Q3 21 3 20Z',
        explore:'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM16.3 7.7 14 14 7.7 16.3 10 10Z',
        library:'M4 3v18M9 3v18M14 4l6 16',
        favorite:'M12 20.5 3.8 12C-2 5.3 6.9-.5 12 6.3 17.1-.5 26 5.3 20.2 12Z',
        recent:'M3.3 8a9.5 9.5 0 1 1-.2 7M3 3v6h6M12 6.8V12l3.5 2',
        queue:'M3 5H21M3 12H13M3 19H13M17 10 22 15 17 20Z',
        back:'m15 5-7 7 7 7',forward:'m9 5 7 7-7 7',
        play:'M6 4Q6 2 8 3L21 11Q22.5 12 21 13L8 21Q6 22 6 20Z',
        pause:'M5 4H10V20H5ZM14 4H19V20H14Z',
        previous:'M4 4H7V20H4ZM20 4 7 12 20 20Z',next:'M20 4H17V20H20ZM4 4 17 12 4 20Z',
        shuffle:'M3 6H5C11.5 6 12 18 18 18H21M18 15 21 18 18 21M3 18H5Q7 18 9 15M14 8Q16 6 18 6H21M18 3 21 6 18 9',
        repeat:'M3 11V9Q3 5 7 5H20M17 2 20 5 17 8M21 13V15Q21 19 17 19H4M7 16 4 19 7 22',
        volume:'M3 9H7L12 5V19L7 15H3ZM16 8Q19 12 16 16M19 5Q24 12 19 19',
        mute:'M3 9H7L12 5V19L7 15H3ZM16 9 22 15M22 9 16 15',
        mini:'M2 5H22V19H2ZM12 11H19V16H12Z',expand:'M4 10V4H10M14 4H20V10M20 14V20H14M4 14V20H10',
        close:'M6 6 18 18M6 18 18 6',music:'M8 16V5L20 3V14M8 17.5A3 2.5 0 1 1 2 17.5 3 2.5 0 1 1 8 17.5ZM20 15.5A3 2.5 0 1 1 14 15.5 3 2.5 0 1 1 20 15.5Z',
        switch:'M5 18 19 4M7 4H19V16',search:'M18 10.5A7.5 7.5 0 1 1 3 10.5 7.5 7.5 0 1 1 18 10.5ZM16 16 21 21',
        down:'m5 9 7 7 7-7',up:'m5 15 7-7 7 7'
    };
    function node(tag, cls, parent, text) {
        const el=document.createElement(tag);
        if(cls)el.className=cls;
        if(text!=null)el.textContent=text;
        parent?.append(el);
        return el;
    }
    function glyph(key) {
        const ns='http://www.w3.org/2000/svg';
        const svg=document.createElementNS(ns,'svg');
        svg.setAttribute('viewBox','0 0 24 24');
        svg.setAttribute('aria-hidden','true');
        if(['play','pause','next','previous'].includes(key))svg.setAttribute('class','solid');
        const path=document.createElementNS(ns,'path');
        path.setAttribute('d',icons[key]);
        svg.append(path);
        return svg;
    }
    function btn(parent, cls, label, icon, action) {
        const b=node('button',cls,parent);
        b.type='button';
        describe(b,label);
        if(icon)b.append(glyph(icon));
        b.addEventListener('click',()=>typeof action==='function'?action():command(action));
        return b;
    }
    function describe(b,label){
        if(b.title===label)return;
        b.title=label;
        b.setAttribute('aria-label',label);
    }
    function iconSet(b,key,label){
        if(b.dataset.icon!==key){
            b.dataset.icon=key;
            b.replaceChildren(glyph(key));
            describe(b,label);
        }
    }
    function art(parent,url){
        const el=node('img','',parent);
        el.alt='';
        el.loading='lazy';
        el.decoding='async';
        if(url)el.src=url;
        return el;
    }
    function mark(parent) {
        const m=node('span','rf-mark',parent);
        for(let i=0;i<5;i++)node('i','',m);
    }
    node('style','',document.head,riffCSS);
    const shell=node('div','',document.body);
    shell.id='riff';
    const side=node('aside','rf-side',shell);
    const logo=btn(side,'rf-logo','Riff',null,'home');
    mark(logo);
    node('span','',logo,'Riff');
    const tabs={};
    function tab(key,title,icon=key){
        const b=btn(side,'rf-tab',title,icon,key);
        tabs[key]=b;
        node('span','',b,title);
    }
    tab('home','Home');
    tab('explore','Explore');
    tab('library','Library');
    node('div','rf-line',side);
    node('div','rf-label',side,'On this Mac');
    tab('favorites','Favorites','favorite');
    tab('recent','Recently Played');
    const lists=node('div','rf-lists',side);
    const bottom=node('div','rf-bottom',side);
    const source=btn(bottom,'rf-source','Switch to YouTube Music layout  ⇧⌘Y',null,'layout');
    const vinyl=node('span','rf-vinyl',source);
    vinyl.append(glyph('play'));
    node('span','',source,'YouTube Music');
    source.append(glyph('switch'));
    const historyBar=node('div','rf-history',shell);
    btn(historyBar,'','Back  ⌘[','back','back');
    btn(historyBar,'','Forward  ⌘]','forward','forward');
    const panel=node('section','rf-panel',shell);
    panel.hidden=true;
    const toast=node('div','rf-toast',shell);
    toast.setAttribute('role','status');
    let toastTimer;
    function notify(text){
        toast.textContent=text;
        toast.classList.add('visible');
        clearTimeout(toastTimer);
        toastTimer=setTimeout(()=>toast.classList.remove('visible'),1900);
    }
    const footer=node('footer','',shell);
    footer.id='riff-player';
    const song=node('div','rf-song',footer);
    const info=btn(song,'rf-info','Now playing',null,'details');
    const cover=node('div','rf-cover',info);
    mark(cover);
    const coverImg=art(cover);
    const names=node('div','rf-names',info);
    const title=node('strong','',names,'Nothing playing');
    title.id='riff-title';
    const artist=node('span','',names,'Search YouTube Music');
    artist.id='riff-artist';
    const heart=btn(song,'rf-heart','Add to Favorites  ⌘L','favorite','favorite');
    const center=node('div','rf-center',footer);
    const controls=node('div','rf-controls',center);
    const shuffle=btn(controls,'rf-shuffle','Shuffle','shuffle','shuffle');
    btn(controls,'','Previous  ⌘←','previous','previous');
    const play=btn(controls,'rf-play','Play','play','play');
    btn(controls,'','Next  ⌘→','next','next');
    const repeat=btn(controls,'rf-repeat','Repeat','repeat','repeat');
    const progress=node('div','rf-seek',center);
    const elapsed=node('span','',progress,'0:00');
    function slider(parent,label,max){
        const el=node('input','',parent);
        el.type='range'; el.min=0; el.max=max; el.value=0; el.step='any';
        el.setAttribute('aria-label',label);
        return el;
    }
    const position=slider(progress,'Playback position',100);
    const duration=node('span','',progress,'0:00');
    const tools=node('div','rf-tools',footer);
    const queue=btn(tools,'','Queue  ⌘6','queue','queue');
    const mute=btn(tools,'','Mute','volume','mute');
    const volume=slider(tools,'Volume',1);
    const mini=btn(tools,'rf-mini','Mini player  ⇧⌘M','mini','mini');
    let local='', current=null, lastMsg='', lastRecent='', busySeek=false, busyVol=false;
    let standard=init.standard, compact=init.compact;
    // A watch page can contain tens of thousands of nodes. Locate the media
    // elements once and rebind if YouTube replaces them on navigation.
    let layoutNode, barNode, videoNode, guideNode;
    const layout=()=>layoutNode?.isConnected ? layoutNode : (layoutNode=document.getElementById('layout')||$('ytmusic-app-layout'));
    const bar=()=>barNode?.isConnected ? barNode : (barNode=$('ytmusic-player-bar,ytmusic-miniplayer',layout()));
    const guide=()=>guideNode?.isConnected ? guideNode : (guideNode=document.getElementById('guide-renderer')||$('ytmusic-guide-renderer'));
    const video=()=>{
        if(videoNode?.isConnected)return videoNode;
        const movie=document.getElementById('movie_player');
        return videoNode=$('video.html5-main-video',movie)||$('video,audio',movie)||$('video.html5-main-video')||$('video,audio');
    };
    const inAd=()=>{
        const classes=document.getElementById('movie_player')?.classList;
        return !!(classes?.contains('ad-showing')||classes?.contains('ad-interrupting')||bar()?.hasAttribute('is-ad'));
    };
    const clean=e=>e?.textContent?.trim().replace(/\s+/g,' ')||'';
    const favoriteIDs=new Set(data.favorites.map(t=>t.id));
    const isFav=id=>favoriteIDs.has(id);
    function updateHeart(){
        const saved=isFav(current?.id);
        heart.classList.toggle('on',saved);
        describe(heart,saved?'Remove from Favorites  ⌘L':'Add to Favorites  ⌘L');
    }
    function favorite(row=current) {
        if(!row?.id){notify('Play a song to add it to Favorites');return}
        if(isFav(row.id)){
            favoriteIDs.delete(row.id);
            data.favorites=data.favorites.filter(t=>t.id!==row.id);
        } else {
            favoriteIDs.add(row.id);
            data.favorites=[row,...data.favorites];
        }
        updateHeart();
        if(local==='favorites')drawPanel();
        else if(rendered==='recent')paintSelection();
        save();
        notify(isFav(row.id)?'Added to Favorites':'Removed from Favorites');
    }
    function select(row) {
        if(row.id===current?.id){ command('play');return }
        if(!validID(row.id))return;
        const link=$('a[href*="watch?v='+row.id+'"],a[href*="&v='+row.id+'"]');
        closePanel();
        if(link)link.click();
        else location.assign('/watch?v='+row.id);
    }
    // Keep at most one local list. The array identity changes only on edits.
    // The queue is live, so never reuse it across opens.
    let rendered='', renderedData=null, renderedRows=[];
    const pendingRows=new WeakMap();
    const rowObserver=new IntersectionObserver(changes=>{
        for(const entry of changes){
            if(!entry.isIntersecting)continue;
            const line=entry.target;
            rowObserver.unobserve(line);
            if(line.isConnected)pendingRows.get(line)?.();
            pendingRows.delete(line);
        }
    },{root:panel, rootMargin:'600px 0px'});
    function paintSelection(){
        for(const {line, num, row, i, toggle} of renderedRows){
            const active=row.id===current?.id;
            if(line.classList.contains('active')!==active){
                line.classList.toggle('active',active);
                num.textContent=active?'':String(i+1);
                if(active)mark(num);
            }
            toggle.classList.toggle('on',isFav(row.id));
        }
    }
    function closePanel(){
        if(!local)return;
        if(local==='queue'){
            rowObserver.disconnect();
            panel.replaceChildren();
            rendered='';
        }
        const clear=$('.rf-clear',panel);
        if(clear?.dataset.confirm){delete clear.dataset.confirm;clear.textContent='Clear history'}
        panel.hidden=true;
        local='';
        syncTabs();
    }
    function openPanel(key){
        if(standard)toggleLayout();
        if(local===key){closePanel();return}
        local=key;
        if(key==='queue'||rendered!==key||renderedData!==data[key]){
            if(rendered)panel.scrollTop=0;
            drawPanel();
        } else paintSelection();
        panel.hidden=false;
        syncTabs();
    }
    function drawPanel(){
        rowObserver.disconnect();
        rendered=local;
        renderedData=data[local];
        renderedRows=[];
        const content=document.createDocumentFragment();
        const head=node('div','rf-head',content);
        const isQueue=local==='queue', f=local==='favorites';
        const label=isQueue?'Queue':f?'Favorites':'Recently Played';
        const hero=node('div','rf-hero '+local,head);
        hero.append(glyph(f?'favorite':local));
        const heading=node('div','',head);
        node('div','rf-label',heading,isQueue?'YouTube Music':'On this Mac');
        node('h1','',heading,label);
        btn(head,'rf-x','Close','close',closePanel);
        const entries=isQueue?all('ytmusic-player-queue-item',document.getElementById('player-page')||document).map(el=>({
            el,title:clean($('.song-title',el)),artist:clean($('.byline',el)),img:$('img',el)?.src,
            active:el.hasAttribute('selected'),duration:clean($('.duration',el))
        })).filter(row=>row.title):data[local];
        const rows=node('div','rf-rows',content);
        if(!entries.length){
            node('h2','',rows,isQueue?'Your queue is empty':f?'No favorites yet':'No recent songs');
            node('p','',rows,isQueue?'Play a song to see what’s up next.':f?'Click the heart beside a playing song to save it here.':'Songs you play in Riff will appear here.');
            node('span','',btn(rows,'rf-find','Search music','search','search'),'Search music');
        } else {
            if(local==='recent') {
                const b=btn(head,'rf-clear','Clear recent songs',null,()=>{
                    if(b.dataset.confirm){
                        data.recent=[];save();drawPanel();updateLists();
                    } else {b.dataset.confirm='yes';b.textContent='Click again to clear'}
                });
                b.textContent='Clear history';
            }
            // Reserve the entire scroll range, but construct controls only near the viewport.
            function fill(line,row,i){
                const active=isQueue?row.active:row.id===current?.id;
                if(active)line.classList.add('active');
                const entry=btn(line,'rf-entry',row.title,null,()=>{
                    if(!isQueue)select(row);
                    else if(active)command('play');
                    else { const el=$('ytmusic-play-button-renderer',row.el)||row.el; el.click() }
                });
                const num=node('span','rf-num',entry,''+(i+1));
                if(active) {num.textContent='';mark(num)}
                if(row.img?.startsWith('https://'))art(entry,row.img);
                else node('div','rf-fallback',entry).append(glyph('music'));
                const text=node('div','rf-names',entry);
                node('strong','',text,row.title);
                node('span','',text,row.artist);
                if(isQueue)node('span','rf-len',line,row.duration);
                else {
                    const toggle=btn(line,'rf-heart'+(isFav(row.id)?' on':''),'Toggle favorite','favorite',()=>favorite(row));
                    renderedRows.push({line,num,row,i,toggle});
                }
            }
            entries.forEach((row,i)=>{
                const line=node('div','rf-row',rows);
                if(i<16)fill(line,row,i);
                else {
                    pendingRows.set(line,()=>fill(line,row,i));
                    rowObserver.observe(line);
                }
            });
        }
        panel.replaceChildren(content);
    }
    let listKey='';
    function updateLists(){
        const playlists=all('ytmusic-guide-entry-renderer:not([is-primary])',guide()).filter(e=>clean(e));
        const tracks=data.recent.slice(0,8);
        const key=playlists.length ? playlists.map(e=>clean(e)).join('|') : tracks.map(t=>t.id+t.img).join('|');
        if(key===listKey)return;
        listKey=key;
        lists.replaceChildren();
        if(!key)return;
        node('div','rf-line',lists);
        node('div','rf-label',lists,playlists.length?'Playlists':'Jump back in');
        if(playlists.length){
            for(const e of playlists){
                const b=btn(lists,'rf-list',clean(e),'music',()=>{closePanel();e.click()});
                node('span','',b,clean($('.title',e))||clean(e));
            }
        } else {
            for(const t of tracks){
                const b=btn(lists,'rf-list',t.title,null,()=>select(t));
                if(t.img)art(b,t.img); else b.append(glyph('music'));
                const names=node('div','rf-names',b);
                node('strong','',names,t.title);
                node('span','',names,t.artist);
            }
        }
    }

    const clock=s=> {
        const n=Math.max(0,Number.isFinite(s)?Math.floor(s):0);
        const pad=n=>String(n).padStart(2,'0');
        return (n>=3600?Math.floor(n/3600)+':'+pad(Math.floor(n/60)%60):Math.floor(n/60))+':'+pad(n%60);
    };
    function paint(el,val,max){
        if(!max || !Number.isFinite(val))val=0;
        const percent=Math.max(0,Math.min(100,val/max*100))||0;
        const step=Math.round(percent*10);
        if(step===el.riffStep && +el.max===el.riffMax)return;
        el.riffMax=+el.max;
        el.riffStep=step;
        el.style.setProperty('--pos',step/10+'%');
        if(+el.value!==val)el.value=val;
    }
    let lastSecond=-1, lastDuration=-1;
    function timeUpdate(v=video()){
        if(standard || !v || busySeek)return;
        const total=Number.isFinite(v.duration)?v.duration:0;
        const second=Math.floor(v.currentTime);
        if(lastDuration!==total){
            lastDuration=total;
            position.max=total;
            position.riffStep=null;
            duration.textContent=clock(total);
        }
        const disabled=!total||inAd();
        if(position.disabled!==disabled)position.disabled=disabled;
        paint(position,v.currentTime,total);
        if(lastSecond!==second){
            lastSecond=second;
            elapsed.textContent=clock(second);
        }
    }
    function volumeUpdate(v=video()){
        if(standard||!v||busyVol)return;
        paint(volume,v.muted?0:v.volume,1);
        iconSet(mute,(v.muted||!v.volume)?'mute':'volume',v.muted?'Unmute':'Mute');
    }
    position.oninput=()=>{
        lastSecond=-1;
        busySeek=true;
        paint(position,+position.value,+position.max);
        elapsed.textContent=clock(+position.value);
    };
    position.onchange=()=>{
        const v=video();
        if(v&&!inAd())v.currentTime=+position.value;
        busySeek=false;
    };
    position.onpointercancel=()=>{busySeek=false};
    volume.oninput=()=>{
        const v=video();
        if(!v)return;
        busyVol=true;
        v.muted=false;v.volume=+volume.value;
        paint(volume,v.volume,1);
    };
    volume.onchange=volume.onpointercancel=()=>{busyVol=false};
    function control(key){
        const root=bar();
        const sel={play:'#play-pause-button,.play-pause-button',previous:'.previous-button',
            next:'.next-button',shuffle:'.shuffle',repeat:'.repeat',details:'.toggle-player-page-button'}[key];
        const modern={play:'PlayPause',next:'Next',previous:'Previous',repeat:'Repeat',shuffle:'Shuffle'};
        const classic=$(sel,root)||(modern[key]&&$('.ytmusicPlayerControls'+modern[key]+'Button button',root));
        if(classic)return classic;
        const match={play:/^(play|pause)$/i,previous:/^previous/i,next:/^next/i,shuffle:/shuffle/i,
            repeat:/repeat/i,details:/player page|expand player|collapse player|open player|close player/i}[key];
        const found=all('button,[role="button"]',root).find(e=>match.test(e.getAttribute('aria-label')||e.title)) ||
            all('button',root).find(e=>e.parentElement.className?.toLowerCase().includes(key+'button'));
        if(found)return found;
        const middle=all('.ytMusicMiniPlayerMiddleSection button',root).filter(b=>b.offsetWidth);
        if(middle.length===5)return middle[['shuffle','previous','play','next','repeat'].indexOf(key)];
        if(middle.length===3)return middle[['previous','play','next'].indexOf(key)];
    }
    function search(){
        closePanel();
        const field=$('ytmusic-search-box input');
        if(field){field.focus();field.select()}
    }
    function toggleLayout(){
        standard=!standard;
        closePanel();
        html.classList.toggle('riff',!standard);
        native('standard',standard);
        window.dispatchEvent(new Event('resize'));
        syncTrack();
    }
    function command(key){
        let v;
        switch(key){
        case 'home':case 'explore':case 'library':{
            const index=['home','explore','library'].indexOf(key);
            closePanel();
            const root=guide();
            const link=all('ytmusic-guide-entry-renderer[is-primary]',root)[index]||all('ytmusic-guide-entry-renderer',root)[index];
            if(link){
                syncTabs(key);
                link.click();
                clearTimeout(navTimeout);
                navTimeout=setTimeout(()=>syncTabs(),1200);
            }
            else if(index===0)$('ytmusic-logo a')?.click();
            else notify('Open YouTube Music with ⇧⌘Y to continue');
            break;
        }
        case 'navigate':navigate();break;
        case 'search':search();break;
        case 'queue':case 'recent':case 'favorites':openPanel(key);break;
        case 'favorite':favorite();break;
        case 'back':if(local)closePanel();else native('back');break;
        case 'forward':closePanel();native('forward');break;
        case 'mini':native('mini');break;
        case 'compact':case 'expand':
            compact=key==='compact';
            html.classList.toggle('riff-compact',compact);
            iconSet(mini,compact?'expand':'mini',compact?'Full player  ⇧⌘M':'Mini player  ⇧⌘M');
            break;
        case 'layout':toggleLayout();break;
        case 'skip':case 'rewind':
            v=video();
            if(v&&!inAd()&&Number.isFinite(v.duration))v.currentTime=Math.max(0,Math.min(v.duration,v.currentTime+(key==='skip'?10:-10)));
            break;
        case 'mute':v=video();if(v){if(!v.volume)v.volume=.5;else v.muted=!v.muted}break;
        case 'play':case 'details':case 'next':case 'previous':case 'shuffle':case 'repeat':{
            if(key==='details' && compact){native('mini');return}
            if(key==='details' && local)closePanel();
            v=video();
            if(!current&&!v?.currentSrc){if(compact)native('mini');search();return}
            const button=control(key);
            if(button)button.click();
            else if(key==='play'&&v){if(v.paused)v.play().catch(()=>{});else v.pause()}
            else if(key==='details')$('.ytmusicTrackInfoThumbnailWrapper,.ytMusicMiniPlayerLeftSection',bar())?.click();
            else notify('This control isn’t available for this track');
            schedule();
            break;
        }
        }
    }
    window.riff=command;
    let navTimeout;
    function syncTabs(requested){
        const active=requested||local||({'/':'home','/explore':'explore','/library':'library'}[location.pathname]);
        for(const [key,b] of Object.entries(tabs))b.classList.toggle('active',key===active);
        queue.classList.toggle('on',local==='queue');
    }
    let resolvedKey='', resolvedID='', pendingKey='', lastQueueKey='';
    function resolveTrack(key){
        if(pendingKey===key||resolvedKey===key)return;
        pendingKey=key;
        native('mediaID').then(id=>{
            if(pendingKey!==key)return;
            pendingKey='';
            resolvedKey=key;
            resolvedID=validID(id)?id:'';
            schedule();
        }).catch(()=>{pendingKey=''});
    }
    function syncTrack(){
        const root=bar(), v=video();
        if(!root)return;
        const playing=!!v&&!v.paused&&!v.ended;
        const selected=$('ytmusic-player-queue-item[selected]',document.getElementById('player-page'));
        const meta=navigator.mediaSession?.metadata;
        const songName=clean($('.title,.ytmusicTrackInfoTitle',root))||clean($('[class*="SongTitle"],[class*="TrackTitle"]',root))||clean($('.song-title',selected))||meta?.title||'';
        const byline=clean($('.byline,.ytmusicTrackInfoByline',root))||clean($('.byline',selected))||meta?.artist||'';
        const performer=byline.split(/\s*[•·]\s*/)[0];
        const metaArt=meta?.title===songName?meta.artwork?.at(-1)?.src:null;
        const images=[metaArt,$('img',selected)?.src,$('img',root)?.src].filter(u=>u?.startsWith('https://'));
        let image=images[0]||'';
        const ad=inAd();
        const pathID=new URL(location.href).searchParams.get('v');
        const imageID=[image,$('img',selected)?.src,...(meta?.artwork||[]).map(e=>e.src)]
            .map(url=>url?.match(/\/vi(?:_webp)?\/([\w-]{11})\//)?.[1]).find(Boolean);
        const same=current?.title===songName && current?.artist===performer;
        const key=songName+'\n'+performer;
        if(songName && !ad && !validID(pathID) && !same)resolveTrack(key);
        const id=validID(pathID)?pathID:((resolvedKey===key && resolvedID) || (same && current.id) || imageID || null);
        if(validID(id) && !ad){
            // The mini player sometimes retains the previous queue item's cover.
            const thumb='https://i.ytimg.com/vi/'+id+'/hqdefault.jpg';
            const last=data.recent[0];
            const wrong = u=>/\/vi(?:_webp)?\//.test(u) && !u.includes('/'+id+'/');
            const stale = u=>last && last.id!==id && last.img===u && last.artist!==performer;
            image=images.find(u=>!wrong(u)&&!stale(u)) || thumb;
            if(last?.id===id && last.img===thumb && image===data.recent[1]?.img)image=thumb;
        }
        const exists=!!songName&&layout()?.getAttribute('player-ui-state')!=='INACTIVE';
        current=exists?{id:ad?null:id,title:songName,artist:performer,img:image}:null;
        const line=current?songName+(performer?' — '+performer:''):'';
        if(lastMsg!==line+playing){
            lastMsg=line+playing;
            window.webkit.messageHandlers.riff.postMessage({op:'track',name:line,playing});
        }
        if(playing&&current?.id&&performer&&image&&!ad&&v.currentTime>0.45&&pendingKey!==key&&
            (lastRecent!==id||(data.recent[0]?.id===id&&data.recent[0]?.img!==image))){
            lastRecent=id;
            data.recent=[current,...data.recent.filter(t=>t.id!==id)].slice(0,80);
            save();
            updateLists();
        }
        if(standard)return;
        html.classList.toggle('rf-has-track',exists||ad);
        html.classList.toggle('rf-ad',ad);
        const label=current?.title||'Nothing playing';
        const subtitle=current?.artist||'Search YouTube Music';
        if(title.textContent!==label)title.textContent=label;
        if(artist.textContent!==subtitle)artist.textContent=subtitle;
        if(image&&coverImg.getAttribute('src')!==image)coverImg.src=image;
        const hideArt=!current||!image;
        if(coverImg.hidden!==hideArt)coverImg.hidden=hideArt;
        if(heart.disabled!==!current?.id)heart.disabled=!current?.id;
        updateHeart();
        iconSet(play,playing?'pause':'play',playing?'Pause':'Play');
        const mode=root.getAttribute('repeat-mode');
        const pressed=el=>el?.getAttribute('aria-pressed')==='true'||el?.hasAttribute('active')||$('[aria-pressed="true"]',el);
        repeat.classList.toggle('on',mode?mode!=='NONE':pressed(control('repeat')));
        repeat.classList.toggle('one',mode==='ONE');
        shuffle.classList.toggle('on',!!pressed(control('shuffle'))||root.hasAttribute('shuffle-on'));
        const queueKey=id+'|'+songName+'|'+image;
        if(local==='queue'&&lastQueueKey!==queueKey)drawPanel();
        else if(local==='recent'||local==='favorites'){
            if(renderedData!==data[local])drawPanel();
            else if(lastQueueKey!==queueKey)paintSelection();
        }
        lastQueueKey=queueKey;
        timeUpdate(v);
        volumeUpdate(v);
    }

    // Merge event bursts before paint. WebKit pauses animation frames in
    // hidden windows, but navigation and the macOS menu still need updates.
    function batch(update){
        let pending=false, frame, timeout;
        function flush(){
            if(!pending)return;
            cancelAnimationFrame(frame);
            clearTimeout(timeout);
            pending=false;
            update();
        }
        document.addEventListener('visibilitychange',flush);
        return ()=>{
            if(pending)return;
            pending=true;
            if(document.hidden)queueMicrotask(flush);
            else {
                frame=requestAnimationFrame(flush);
                // Occluded Mac windows can stop drawing before visibility changes.
                timeout=setTimeout(flush,80);
            }
        };
    }
    const schedule=batch(syncTrack);

    function decorateHome(){
        if(location.pathname!=='/')return;
        const first=$('ytmusic-carousel-shelf-renderer',document.getElementById('browse-page')||$('ytmusic-browse-response'));
        if(!first)return false;
        if(first.classList.contains('rf-quick'))return true;
        const tiles=first.getElementsByTagName('ytmusic-two-row-item-renderer');
        if(tiles.length<6)return false;
        if($('.music-video',first))return true;
        first.classList.add('rf-quick');
        first.addEventListener('click',e=>{
            if(!html.classList.contains('rf-home')||standard||e.target.closest('a,button,ytmusic-play-button-renderer'))return;
            const tile=e.target.closest('ytmusic-two-row-item-renderer');
            if(tile)$('a.image-wrapper',tile)?.click();
        });
        return true;
    }

    let boundLayout, boundBar, boundGuide;
    const refreshLists=batch(updateLists);
    const layoutEvents=new MutationObserver(schedule);
    const playerEvents=new MutationObserver(schedule);
    const guideEvents=new MutationObserver(refreshLists);
    function bind(){
        const base=layout(), player=bar(), menu=guide();
        if(!base||!player)return false;
        if(boundLayout!==base){
            layoutEvents.disconnect();
            boundLayout=base;
            layoutEvents.observe(base,{attributeFilter:['player-ui-state','player-page-open','player-visible']});
        }
        if(boundBar!==player){
            playerEvents.disconnect();
            boundBar=player;
            playerEvents.observe(player,{subtree:true,attributeFilter:['repeat-mode','shuffle-on','is-ad','src']});
        }
        if(boundGuide!==menu){
            guideEvents.disconnect();
            boundGuide=menu;
            if(menu)guideEvents.observe(menu,{subtree:true,childList:true});
            refreshLists();
        }
        return true;
    }

    // The feed may keep appending rows indefinitely. Never observe the whole
    // feed after startup. Recheck the top shelf only as a route loads.
    let retryHome;
    function updateRoute(){
        bind();
        syncTabs();
        const home=location.pathname==='/';
        html.classList.toggle('rf-home',home);
        clearTimeout(retryHome);
        if(home&&!decorateHome()){
            retryHome=setTimeout(()=>{
                if(!decorateHome())retryHome=setTimeout(decorateHome,1800);
            },600);
        }
        if(videoNode?.currentSrc)schedule();
    }
    const navigate=batch(updateRoute);
    document.addEventListener('keydown',e=>{
        if(standard || e.metaKey||e.altKey||e.ctrlKey||e.shiftKey)return;
        if(e.key==='Escape'&&local){closePanel();e.preventDefault();e.stopImmediatePropagation();return}
        if(e.code==='Space' && !e.target.closest('input,textarea,select,[contenteditable="true"],button:not(#riff button),[role="textbox"]') && current){
            e.preventDefault();e.stopImmediatePropagation();
            if(!e.repeat)command('play');
        }
    },true);
    document.addEventListener('focusin',e=>{if(local&&e.target.closest('ytmusic-search-box'))closePanel()});
    document.addEventListener('click',e=>{
        if(local&&e.target.closest('ytmusic-nav-bar'))closePanel();
    },true);
    document.addEventListener('timeupdate',e=>{
        const v=e.target;
        if(v!==video())return;
        timeUpdate(v);
        if((current?.id&&lastRecent!==current.id&&v.currentTime>0.45)||
           (!standard&&inAd()!==html.classList.contains('rf-ad')))schedule();
    },true);
    for(const ev of ['play','pause','playing','ended','loadedmetadata','emptied','durationchange','seeked']){
        document.addEventListener(ev,e=>{
            if(e.target.matches?.('video.html5-main-video'))videoNode=e.target;
            if(e.target!==video())return;
            if(ev==='play'||ev==='pause'){
                const paused=e.target.paused;
                iconSet(play,paused?'play':'pause',paused?'Play':'Pause');
            }
            schedule();
        },true);
    }
    document.addEventListener('volumechange',e=>{if(e.target===video())volumeUpdate(e.target)},true);
    for(const ev of ['yt-navigate-finish','yt-page-data-updated','ytmusic-navigate-finish','popstate','pageshow','load']){
        window.addEventListener(ev,navigate);
    }
    if(window.navigation)window.navigation.addEventListener('currententrychange',navigate);
    function ready(){
        if(!bind())return false;
        html.classList.toggle('riff',!standard);
        if(compact)command('compact');
        updateRoute();
        syncTrack();
        native('ready');
        return true;
    }
    if($('title'))new MutationObserver(navigate).observe($('title'),{childList:true});
    if(!ready()){
        const observer=new MutationObserver(()=>{if(ready())observer.disconnect()});
        observer.observe(document.body,{childList:true,subtree:true});
        setTimeout(()=>observer.disconnect(),20000);
    }
})().catch(err=>{window.riffError=String(err)+' '+err.stack;document.documentElement.classList.remove('riff')});
