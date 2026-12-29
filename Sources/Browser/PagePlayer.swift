import SwiftUI
import WebKit

/// Phim đang phát bằng trình phát của chính trang.
struct PageFilm: Equatable {
    var time = 0.0
    /// 0 khi chưa biết hoặc phát trực tiếp.
    var length = 0.0
    var rate = 1.0
    var isPaused = false
    var isLive = false
    /// Đang ở cửa sổ nhỏ.
    var isFloating = false
    /// Đang toàn màn hình.
    var isFull = false
    var canFull = false
    var canFloat = false

    init?(_ body: Any?) {
        guard let info = body as? JSONMap, info.flag("on") else { return nil }
        func value(_ key: String) -> Double { (info[key] as? NSNumber)?.doubleValue ?? 0 }
        time = value("time")
        length = value("length")
        rate = value("rate")
        isPaused = info.flag("paused")
        isLive = info.flag("live")
        isFloating = info.flag("floating")
        isFull = info.flag("wide")
        canFull = info.flag("full")
        canFloat = info.flag("float")
    }

    /// Phim thật thường dài nhất trang; quảng cáo thì ngắn.
    var weight: Double { isLive ? .infinity : length }
}

/// Chạy trong mọi khung, ở "thế giới" riêng nên trang không thấy và không bị đổi gì. Chỉ bấm hộ các nút
/// mà trình phát nào của iPhone cũng có. Bài thử: `research/capture/film_test.py`.
enum PagePlayerScript {
    @MainActor static let world = WKContentWorld.world(name: "rpm")

    static func command(_ name: String, _ value: Double) -> String {
        "window.__rpmFilm?window.__rpmFilm('\(name)',\(value)):{on:false}"
    }

    /// Chỉ chạy trong thẻ ẩn: nhiều trang bấm phát rồi mới đưa link phim. Tắt tiếng, bấm phát ngay trên khung phim hoặc
    /// nút phát của các trình phát web thông dụng; không bấm vào chỗ khác của trang.
    static let starter = #"""
(function(){
function go(){try{
 var v=[].slice.call(document.querySelectorAll('video')).sort(function(a,b){return b.offsetWidth*b.offsetHeight-a.offsetWidth*a.offsetHeight;})[0];
 [].forEach.call(document.querySelectorAll('video,audio'),function(m){m.muted=true;});
 if(v&&!v.paused&&v.readyState>1)return;
 var b=document.querySelector('.jw-display-icon-container,.vjs-big-play-button,.plyr__control--overlaid,.art-control-playAndPause,.dplayer-play-icon,.dplayer-mobile-play');
 if(b)b.click();
 if(v){var p=v.play();if(p)p.catch(function(){});}
}catch(e){}}
[1500,5000,10000].forEach(function(t){setTimeout(go,t);});
document.addEventListener('playing',function(e){e.target.muted=true;},true);
})();
"""#

    static let source = #"""
(function(){
if(window.__rpmFilm)return;
var cur=null,FLOAT='picture-in-picture';
function weight(v){return v.duration===Infinity?1e12:v.duration||0;}
function alive(v){return !!v&&v.isConnected&&v.readyState>0;}
// phim là video dài nhất; ảnh động câm lặp lại và đoạn dưới 20 giây thì bỏ qua
function film(v){return alive(v)&&!(v.muted&&v.loop)&&weight(v)>=20;}
function pick(){var best=film(cur)?cur:null;
 [].forEach.call(document.querySelectorAll('video'),function(v){if(film(v)&&(!best||weight(v)>weight(best)))best=v;});
 return cur=best;}
function state(){var v=pick();if(!v)return{on:false};var live=v.duration===Infinity;
 return{on:true,time:v.currentTime||0,length:live?0:v.duration||0,live:live,rate:v.playbackRate,paused:v.paused,
  floating:v.webkitPresentationMode===FLOAT,wide:!!v.webkitDisplayingFullscreen,full:!!v.webkitSupportsFullscreen,
  float:!v.disablePictureInPicture&&!!v.webkitSupportsPresentationMode&&v.webkitSupportsPresentationMode(FLOAT)};}
window.__rpmFilm=function(name,x){var v=pick();
 if(v)try{
  if(name==='toggle'){if(v.paused)v.play();else v.pause();}
  else if(name==='skip'){var end=v.duration===Infinity?1e12:v.duration-1;v.currentTime=Math.max(0,Math.min(end,v.currentTime+x));}
  else if(name==='rate'){v.defaultPlaybackRate=x;v.playbackRate=x;}
  else if(name==='full'){v.webkitEnterFullscreen();if(v.paused)v.play();}
  else if(name==='float'){v.webkitSetPresentationMode(v.webkitPresentationMode===FLOAT?'inline':FLOAT);}
 }catch(e){return{on:false};}
 return state();};
['playing','pause','durationchange','webkitpresentationmodechanged'].forEach(function(n){
 document.addEventListener(n,function(e){if(!(e.target instanceof HTMLVideoElement))return;
  var s=state();if(s.on)window.webkit.messageHandlers.film.postMessage(s);},true);});
})();
"""#
}

/// Bộ nút cho phim đang phát trên trang, nằm đầu bảng video.
struct PageFilmCard: View {
    let tab: BrowserTab
    let film: PageFilm
    let goFull: () -> Void
    let goFloating: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Đang mở trên trang").font(.body.weight(.semibold))
                Spacer(minLength: 8)
                Text(film.isLive ? "Trực tiếp" : clock(Int64(film.time * 1000)) + " / " + clock(Int64(film.length * 1000)))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Palette.textMuted)
            }
            HStack(spacing: 8) {
                round("gobackward.10", "Lùi 10 giây") { tab.command("skip", -10) }
                round(film.isPaused ? "play.fill" : "pause.fill", film.isPaused ? "Phát" : "Dừng") { tab.command("toggle") }
                round("goforward.10", "Tới 10 giây") { tab.command("skip", 10) }
                Menu {
                    ForEach([0.5, 0.75, 1, 1.25, 1.5, 1.75, 2], id: \.self) { rate in
                        Button { tab.command("rate", rate) } label: {
                            if abs(film.rate - rate) < 0.01 { Label(Self.speed(rate), systemImage: "checkmark") } else { Text(Self.speed(rate)) }
                        }
                    }
                } label: {
                    Text(Self.speed(film.rate))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Palette.thumb, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityLabel("Tốc độ phát")
            }
            HStack(spacing: 10) {
                Button(action: goFull) { wide("Toàn màn hình", Palette.accentButton) }
                    .disabled(!film.canFull)
                    .opacity(film.canFull ? 1 : 0.4)
                Button(action: goFloating) { wide(film.isFloating ? "Về trang" : "Cửa sổ nhỏ", Palette.thumb) }
                    .disabled(!film.canFloat)
                    .opacity(film.canFloat ? 1 : 0.4)
            }
        }
        .padding(14)
        .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
        .task {
            // Bảng đang mở thì đọc lại giờ mỗi giây.
            while !Task.isCancelled {
                await tab.refreshFilm()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.thumb, in: RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityLabel(label)
    }

    private func wide(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.ink(on: color))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(color, in: RoundedRectangle(cornerRadius: 12))
    }

    private static func speed(_ rate: Double) -> String { rate.formatted(.number.precision(.fractionLength(0...2))) + "x" }
}
