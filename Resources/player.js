// Called from Swift with structured arguments, only on the music origin.
// The site owns authentication, the media stream and its playback queue.
if (location.origin !== 'https://music.youtube.com') return null;
const q = (s, root=document) => root?.querySelector(s);
const text = el => el?.textContent?.trim() || '';
const dataText = v => v?.runs?.map(r=>r.text).join('') || v?.simpleText || '';
const app=q('ytmusic-app'), video=q('#movie_player video.html5-main-video') || q('video.html5-main-video');
const bar=q('ytmusic-player-bar,ytmusic-miniplayer');
const movie=document.getElementById('movie_player');
const ad=!!(movie?.classList.contains('ad-showing') || movie?.classList.contains('ad-interrupting') || bar?.hasAttribute('is-ad'));
const navigate = endpoint => {
  if (!app) return false;
  app.dispatchEvent(new CustomEvent('yt-navigate',{detail:{endpoint},bubbles:true,composed:true}));
  return true;
};
function control(key) {
  const selector={play:'#play-pause-button,.play-pause-button',next:'.next-button',previous:'.previous-button',
    shuffle:'.shuffle',repeat:'.repeat'}[key];
  const modern={play:'PlayPause',next:'Next',previous:'Previous',shuffle:'Shuffle',repeat:'Repeat'}[key];
  const b=q(selector,bar) || q('.ytmusicPlayerControls'+modern+'Button button',bar);
  if(b) return b;
  const re={play:/^(play|pause)$/i,next:/^next/i,previous:/^previous/i,shuffle:/shuffle/i,repeat:/repeat/i}[key];
  return Array.from(bar?.querySelectorAll('button,[role=button]')||[]).find(el=>re.test(el.getAttribute('aria-label')||el.title));
}
const active=el=>!!(el?.hasAttribute('active') || el?.getAttribute('aria-pressed')==='true' || q('[aria-pressed=true]',el));
const valid=id=>/^[\w-]{11}$/.test(id||'');
const queueTrack=el=>{
  const d=el.data, a=d?.thumbnail?.thumbnails || [];
  const id=d?.videoId || d?.navigationEndpoint?.watchEndpoint?.videoId;
  return {id:id||'',title:dataText(d?.title)||text(q('.song-title',el)),artist:dataText(d?.shortBylineText)||text(q('.byline',el)),
    duration:dataText(d?.lengthText)||text(q('.duration',el)),img:a.at(-1)?.url||q('img',el)?.src||''};
};
function pageData() {
  const d=q('#browse-page')?.data;
  if(!d?.contents) return '';
  // Only return catalog content, never account credentials or page configuration.
  const excluded=new Set(['menu','trackingParams','clickTrackingParams','accessibility','accessibilityData',
    'overlay','thumbnailOverlay','badges','buttons','multiSelectCheckbox','responseContext','feedbackToken']);
  return JSON.stringify({contents:d.contents,header:d.header},(k,v)=>excluded.has(k)?undefined:v);
}
switch(op){
case 'session': {
  if(!bar || !app || (location.pathname==='/' && !q('#browse-page')?.data?.contents)) return null;
  const signedIn=window.ytcfg?.get?.('LOGGED_IN')===true ||
    (!q('ytmusic-nav-bar .sign-in-link') && !!q('ytmusic-nav-bar #avatar-btn,ytmusic-nav-bar ytmusic-avatar-renderer'));
  const links=Array.from(document.querySelectorAll('ytmusic-guide-entry-renderer:not([is-primary])')).flatMap(el=>{
    const d=el.data, ep=d?.navigationEndpoint?.browseEndpoint;
    const title=dataText(d?.formattedTitle) || text(q('.title',el));
    return title && ep?.browseId ? [{title,browse:ep.browseId,id:'',artist:'',img:''}] : [];
  });
  return {signedIn,links,version:window.ytcfg?.get?.('INNERTUBE_CLIENT_VERSION')||'',home:location.pathname==='/' && signedIn ? pageData():''};
}
case 'accountPage': {
  const before=q('#browse-page')?.data;
  const home=args.key==='FEmusic_home', library=args.key==='FEmusic_library_landing';
  if(!args.params && ((home && location.pathname==='/') || (library && location.pathname==='/library')))return pageData();
  const guide=library && document.querySelectorAll('ytmusic-guide-entry-renderer[is-primary]')[2];
  const endpoint={browseId:guide?.data?.navigationEndpoint?.browseEndpoint?.browseId || args.key};
  if(args.params)endpoint.params=args.params;
  if(!navigate({browseEndpoint:endpoint}))return '';
  for(let i=0;i<48;i++){
    await new Promise(resolve=>setTimeout(resolve,160));
    const page=q('#browse-page')?.data;
    if(page?.contents && page!==before && location.pathname!=='/watch'){
      if(library && !location.pathname.startsWith('/library'))continue;
      if(args.key.startsWith('VL') && new URL(location.href).searchParams.get('list')!==args.key.slice(2))continue;
      return pageData();
    }
  }
  return '';
}
case 'video':
  if(q('ytmusic-app-layout')?.getAttribute('player-ui-state')!=='PLAYER_PAGE_OPEN'){
    q('.toggle-player-page-button,.ytmusicTrackInfoThumbnailWrapper,.ytMusicMiniPlayerLeftSection',bar)?.click();
  }
  return true;
case 'openPage':
  if(args.query)return navigate({searchEndpoint:{query:args.query}});
  if(args.key)return navigate({browseEndpoint:{browseId:args.key,params:args.params||undefined}});
  return false;
case 'watch': {
  const watchEndpoint={videoId:args.id};
  if(args.list)watchEndpoint.playlistId=args.list;
  return valid(args.id) && !ad && navigate({watchEndpoint});
}
case 'signin': {
  const link=q('ytmusic-nav-bar .sign-in-link') || q('ytmusic-nav-bar a[href*="accounts.google.com"]');
  link?.click();return !!link;
}
case 'queue':
  return Array.from(document.querySelectorAll('ytmusic-player-queue-item')).map(queueTrack).filter(t=>valid(t.id));
case 'choose': {
  const el=Array.from(document.querySelectorAll('ytmusic-player-queue-item')).find(el=>el.data?.videoId===args.id);
  if(!el || ad)return false;
  (q('ytmusic-play-button-renderer',el)||el).click(); return true;
}
case 'status': {
  const vd=movie?.getVideoData?.();
  const id=vd?.video_id || new URL(location.href).searchParams.get('v') || '';
  const playing=!!video && !video.paused && !video.ended;
  const state={playing,ad,time:video?.currentTime||0,total:Number.isFinite(video?.duration)?video.duration:0,
    volume:video?.volume??1,muted:!!video?.muted};
  if(!ad && valid(id) && q('ytmusic-app-layout')?.getAttribute('player-ui-state')!=='INACTIVE'){
    const selected=q('ytmusic-player-queue-item[selected]',document.getElementById('player-page'));
    const row=selected && selected.data?.videoId===id ? queueTrack(selected):null;
    const title=row?.title||text(q('.title,.ytmusicTrackInfoTitle',bar))||vd?.title||'';
    const artist=(row?.artist||text(q('.byline,.ytmusicTrackInfoByline',bar))||vd?.author||'').split(/\s*[•·]\s*/)[0];
    const meta=navigator.mediaSession?.metadata;
    const img=row?.img || (meta?.title===title && meta.artwork?.at(-1)?.src) || q('img',bar)?.src || '';
    if(title)state.item={id,title,artist,img};
    state.repeat=bar?.getAttribute('repeat-mode')||(active(control('repeat'))?'ALL':'NONE');
    state.shuffle=!!bar?.hasAttribute('shuffle-on')||active(control('shuffle'));
  }
  return state;
}
case 'volume': if(video){video.muted=false;video.volume=Math.max(0,Math.min(1,args.value))}break;
case 'mute': if(video){ if(!video.volume)video.volume=.5;video.muted=!video.muted }break;
case 'seek': if(video && !ad && Number.isFinite(video.duration))video.currentTime=Math.max(0,Math.min(args.value,video.duration));break;
case 'play': case 'next': case 'previous': case 'shuffle': case 'repeat':{
  if(ad && op!=='play')return false;
  const button=control(op);
  if(button)button.click();
  else if(op==='play' && video){if(video.paused)await video.play();else video.pause()}
  else return false;
  break;
}
}
return true;
