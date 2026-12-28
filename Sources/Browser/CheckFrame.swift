/// Ô kiểm tra "bạn có phải người không" của Cloudflare từ chối khi hàm gốc của trình duyệt bị thay. App không chèn mã,
/// không chặn gì trong khung đó; người dùng vẫn tự bấm ô. Cùng luật với `notInCheck` của readerPM.
enum CheckFrame {
    private static let isCheck = #"""
    (function(){try{var h=location.hostname,p=location.pathname||'';if(!h){var o=String(self.origin||'');
    if(!/^https?:/.test(o))o=(location.ancestorOrigins&&location.ancestorOrigins[0])||'';
    h=(/^https?:\/\/([^\/:]+)/.exec(o)||[])[1]||'';}
    return h==='challenges.cloudflare.com'||/\.challenges\.cloudflare\.com$/.test(h)||p.indexOf('/cdn-cgi/challenge-platform/')===0;}catch(e){return false;}})()
    """#

    /// Bọc một đoạn mã để nó đứng yên trong khung kiểm tra.
    static func outside(_ script: String) -> String { "if(!\(isCheck)){\n\(script)\n}" }

    /// Quy tắc WebKit gỡ mọi quy tắc đứng trước nó; phải có ở cuối từng danh sách.
    static let allow = [
        #"{"trigger":{"url-filter":"^https?://([^/:]+\\.)?challenges\\.cloudflare\\.com[:/]"},"action":{"type":"ignore-previous-rules"}}"#,
        #"{"trigger":{"url-filter":"^https?://[^/]+/cdn-cgi/challenge-platform/"},"action":{"type":"ignore-previous-rules"}}"#,
    ]
}
