import Foundation

/// Dịch chữ trên trang sang tiếng Việt ngay tại chỗ: đoạn đang nhìn thấy trước, trang tải thêm gì thì dịch tiếp.
/// Dùng Google Dịch như phần thông tin phim, nên chữ của trang được gửi tới Google.
enum PageTranslator {
    /// Chạy trong `AdPageScript.world`: trang không thấy các hàm này.
    static let source = #"""
    (function(){
    if(window.__rpmTr)return true;
    var old=new Map(),put=new WeakMap(),n=0,wait=new Map(),off=false;
    var SKIP=/^(SCRIPT|STYLE|NOSCRIPT|TEXTAREA|CODE|PRE|KBD|SAMP|SVG|MATH|INPUT|SELECT|OPTION)$/i;
    function fits(t){var s=t.nodeValue;if(!s||s.trim().length<2||!/\p{L}/u.test(s))return false;if(put.get(t)===s||wait.has(t))return false;
     for(var e=t.parentElement;e;e=e.parentElement){if(SKIP.test(e.tagName)||e.isContentEditable||e.getAttribute('translate')==='no')return false;}
     return !!t.parentElement;}
    window.__rpmTr={
     next:function(most){if(off||!document.body)return[];var w=document.createTreeWalker(document.body,4),t,all=[],H=innerHeight;
      while((t=w.nextNode())&&all.length<4000){if(!fits(t))continue;var r=t.parentElement.getBoundingClientRect();if(!r.width&&!r.height)continue;
       var d=r.bottom<0?-r.bottom+H:r.top>H?r.top-H:0;all.push([d,t]);}
      all.sort(function(a,b){return a[0]-b[0];});
      var out=[],size=0;for(var i=0;i<all.length&&out.length<60;i++){if(all[i][0]>H*3)break;var s=all[i][1].nodeValue.replace(/\s+/g,' ').trim();
       if(out.length&&size+s.length>most)break;size+=s.length;var id=++n;wait.set(all[i][1],id);out.push([id,s.slice(0,most)]);}
      return out;},
     put:function(list){var by={};list.forEach(function(x){by[x[0]]=x[1];});
      wait.forEach(function(id,t){if(!(id in by))return;wait.delete(t);var s=t.nodeValue,v=by[id];if(off)return;
       if(v){if(!old.has(t))old.set(t,s);v=(/^\s/.test(s)?' ':'')+v+(/\s$/.test(s)?' ':'');}else v=s;
       put.set(t,v);if(v!==s)t.nodeValue=v;});return true;},
     undo:function(){off=true;wait.clear();old.forEach(function(s,t){t.nodeValue=s;});old.clear();put=new WeakMap();return true;},
     again:function(){wait.clear();return true;},
     go:function(){off=false;return true;}};
    return true;
    })()
    """#

    static func put(_ list: [(Int, String)]) -> String {
        let body = list.map { [$0.0, $0.1] as [Any] }
        let json = (try? JSONSerialization.data(withJSONObject: body)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        return "window.__rpmTr?window.__rpmTr.put(\(json)):false"
    }

    /// Mỗi câu một dòng; Google gộp hoặc tách dòng thì chia đôi hỏi lại, còn một câu thì nhận nguyên.
    static func translate(_ lines: [String]) async throws -> [String] {
        guard !lines.isEmpty else { return [] }
        let flat = lines.map { $0.replacingOccurrences(of: "\n", with: " ") }
        let out = try await ask(flat.joined(separator: "\n")).components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        if out.count == lines.count { return out }
        if lines.count == 1 { return [out.joined(separator: " ")] }
        let half = lines.count / 2
        async let left = translate(Array(lines[..<half]))
        async let right = translate(Array(lines[half...]))
        return try await left + right
    }

    private static func ask(_ text: String) async throws -> String {
        guard let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=vi&dt=t") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(("q=" + NasPath.escape(text)).utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw NasError(status == 429 ? "Google Dịch bảo hỏi dày quá, chờ vài phút nhé." : "Google Dịch trả lỗi \(status).") }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any], let parts = root.first as? [[Any]] else {
            throw NasError("Google Dịch trả lời lạ.")
        }
        return parts.compactMap { $0.first as? String }.joined()
    }
}
