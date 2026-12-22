/// Chèn vào mọi trang và khung trước khi trang chạy, báo về mỗi link video nó thấy.
/// Bản gốc và bài thử ở `research/capture`; sửa thì sửa cả hai nơi.
enum CaptureScript {
    static let source = #"""
(function(){
if(window.__rpm)return;window.__rpm=1;
var seen={},EXT=/\.(m3u8|mpd|mp4|m4v|webm|mov|mkv)(?:[?#]|$)/i,CT=/mpegurl|dash\+xml|^video\/(?!mp2t|iso\.segment)/i;
function send(u,how,type){try{u=new URL(u,location.href).href;}catch(e){return;}
 if(!/^https?:/.test(u)||seen[u])return;seen[u]=1;
 window.webkit.messageHandlers.media.postMessage({url:u,how:how,type:type||'',page:location.href,ua:navigator.userAgent,top:window===top});}
function look(u,how){if(typeof u==='string'&&EXT.test(u))send(u,how);}
var f=window.fetch;if(f)window.fetch=function(a){var u=a&&a.url||String(a);look(u,'fetch');var p=f.apply(this,arguments);
 p.then(function(r){var t=r.headers.get('content-type')||'';if(CT.test(t))send(r.url||u,'fetch-type',t);},function(){});return p;};
var X=XMLHttpRequest.prototype,o=X.open;X.open=function(m,u){look(String(u),'xhr');
 this.addEventListener('readystatechange',function(){if(this.readyState===2){var t=this.getResponseHeader('content-type')||'';if(CT.test(t))send(this.responseURL||u,'xhr-type',t);}});
 return o.apply(this,arguments);};
var d=Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype,'src');
if(d&&d.set)Object.defineProperty(HTMLMediaElement.prototype,'src',{configurable:true,enumerable:d.enumerable,get:d.get,set:function(v){if(!/^blob:|^data:/.test(v))send(v,'src');d.set.call(this,v);}});
['loadstart','play'].forEach(function(n){document.addEventListener(n,function(e){var v=e.target;if(v&&v.currentSrc&&!/^blob:/.test(v.currentSrc))send(v.currentSrc,n);},true);});
// luồng phụ (Worker): chèn cùng cách nghe vào đầu worker dạng blob, báo về qua BroadcastChannel
var W=window.Worker;if(W&&window.BroadcastChannel){var ch='rpm'+Math.random();new BroadcastChannel(ch).onmessage=function(e){send(e.data,'worker');};
 var shim="(function(){var b=new BroadcastChannel('"+ch+"'),E=/\\.(m3u8|mpd|mp4)(?:[?#]|$)/i,C=/mpegurl|dash\\+xml/i,f=self.fetch;self.fetch=function(a){var u=a&&a.url||String(a);if(E.test(u))b.postMessage(u);var p=f.apply(self,arguments);p.then(function(r){if(C.test(r.headers.get('content-type')||''))b.postMessage(r.url||u);},function(){});return p;};var o=XMLHttpRequest.prototype.open;XMLHttpRequest.prototype.open=function(m,u){if(E.test(u))b.postMessage(String(u));return o.apply(this,arguments);};})();";
 window.Worker=function(u,opt){try{if(/^blob:/.test(String(u))&&!(opt&&opt.type==='module'))u=URL.createObjectURL(new Blob([shim+"importScripts('"+u+"');"],{type:'text/javascript'}));}catch(e){}return new W(u,opt);};window.Worker.prototype=W.prototype;}
try{new PerformanceObserver(function(l){l.getEntries().forEach(function(e){look(e.name,'perf');});}).observe({type:'resource',buffered:true});}catch(e){}
})();
"""#
}
