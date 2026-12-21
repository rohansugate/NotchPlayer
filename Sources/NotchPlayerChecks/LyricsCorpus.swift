#if DEBUG
import Foundation

/// The lyric lines the Chinese cut was measured on, with the words the
/// function-word rule gives them and the words the shipped cut gives them.
/// `cut` differs from `rule` where the tokenizer repaired a clause the cap
/// broke, or where the clause pass kept a closing mark with the word before
/// it (「你是 / 我的眼」 rather than 「你是 / 我的 / 眼」). A failure here
/// after a macOS update means the corpus needs re-measuring, not the numbers
/// patching. `compounds` are words in these lines that a cut must never
/// split. Measured on the 46 sung lines before the three bracket lines were
/// added: the rule cuts 70 stars and tears 没有; the tokenizer's words alone
/// would cut 103 (too choppy); its words grouped into phrases would cut 77
/// and still tear 脑海; the shipped cut tears nothing at 70.
enum LyricsCorpus {
    struct Line {
        let text: String
        let rule: [String]
        let cut: [String]
    }

    static let compounds: [String] = [
        "十年", "之前", "认识", "眼泪", "明白", "夜空", "中国", "时间",
        "朋友", "红尘", "作伴", "小鸟", "可惜", "起风", "歌声", "脑海",
        "存在", "猝不及防", "东西", "在乎", "在意", "呢喃", "了如指掌", "了解",
        "了不起", "着急", "着火", "马路", "以后", "说过", "走了", "再见",
        "一起", "走过", "日子", "多少", "重来", "孤单", "时候", "阳光",
        "风雨", "明天", "幸运", "错过", "大雨", "原来", "等到", "悲伤",
        "爱情", "因为", "轻易", "心里", "只有", "没有", "终于", "一生",
        "我们", "我的", "你的", "他的", "可以"
    ]

    static let lines: [Line] = [
        Line(text: "十年之前我不认识你", rule: ["十年之前我不", "认识你"], cut: ["十年之前", "我不认识你"]),
        Line(text: "我的心里只有你没有他", rule: ["我的", "心里只有你没", "有他"], cut: ["我的心里", "只有你", "没有他"]),
        Line(text: "因为爱情不会轻易悲伤", rule: ["因为爱情不会", "轻易悲伤"], cut: ["因为爱情不会", "轻易悲伤"]),
        Line(text: "后来终于在眼泪中明白", rule: ["后来终于在", "眼泪中明白"], cut: ["后来终于在", "眼泪中明白"]),
        Line(text: "夜空中最亮的星", rule: ["夜空中最亮的星"], cut: ["夜空中最亮的星"]),
        Line(text: "你是我的眼", rule: ["你是", "我的眼"], cut: ["你是", "我的眼"]),
        Line(text: "我爱你中国", rule: ["我爱你中国"], cut: ["我爱你中国"]),
        Line(text: "时间都去哪儿了", rule: ["时间都去哪儿了"], cut: ["时间都去哪儿了"]),
        Line(text: "朋友一生一起走", rule: ["朋友一生一起走"], cut: ["朋友一生一起走"]),
        Line(text: "让我们红尘作伴", rule: ["让我们红尘作伴"], cut: ["让我们红尘作伴"]),
        Line(text: "我是一只小小鸟", rule: ["我是", "一只小小鸟"], cut: ["我是", "一只小小鸟"]),
        Line(text: "可惜不是你", rule: ["可惜不是你"], cut: ["可惜不是你"]),
        Line(text: "说散就散", rule: ["说散就散"], cut: ["说散就散"]),
        Line(text: "起风了", rule: ["起风了"], cut: ["起风了"]),
        Line(text: "我的歌声里", rule: ["我的", "歌声里"], cut: ["我的", "歌声里"]),
        Line(text: "你存在我深深的脑海里", rule: ["你存在", "我深深的", "脑海里"], cut: ["你存在", "我深深的", "脑海里"]),
        Line(text: "让人猝不及防的东西", rule: ["让人猝不及防的", "东西"], cut: ["让人猝不及防的", "东西"]),
        Line(text: "很在乎你", rule: ["很在乎你"], cut: ["很在乎你"]),
        Line(text: "不在乎你", rule: ["不在乎你"], cut: ["不在乎你"]),
        Line(text: "我在意你", rule: ["我在意你"], cut: ["我在意你"]),
        Line(text: "别在意他", rule: ["别在意他"], cut: ["别在意他"]),
        Line(text: "呢喃着", rule: ["呢喃着"], cut: ["呢喃着"]),
        Line(text: "了如指掌", rule: ["了如指掌"], cut: ["了如指掌"]),
        Line(text: "了解你", rule: ["了解你"], cut: ["了解你"]),
        Line(text: "了不起", rule: ["了不起"], cut: ["了不起"]),
        Line(text: "着急的", rule: ["着急的"], cut: ["着急的"]),
        Line(text: "着火了", rule: ["着火了"], cut: ["着火了"]),
        Line(text: "过马路", rule: ["过马路"], cut: ["过马路"]),
        Line(text: "他走了以后我才明白", rule: ["他走了", "以后我才明白"], cut: ["他走了", "以后我才明白"]),
        Line(text: "我们一起去看看", rule: ["我们一起去看看"], cut: ["我们一起去看看"]),
        Line(text: "一起走过的日子", rule: ["一起走过的", "日子"], cut: ["一起走过的", "日子"]),
        Line(text: "有多少爱可以重来", rule: ["有多少爱可以", "重来"], cut: ["有多少爱", "可以重来"]),
        Line(text: "一个人孤单的时候", rule: ["一个人孤单的", "时候"], cut: ["一个人孤单的", "时候"]),
        Line(text: "阳光总在风雨后", rule: ["阳光总在", "风雨后"], cut: ["阳光总在", "风雨后"]),
        Line(text: "那些年错过的大雨", rule: ["那些年错过的", "大雨"], cut: ["那些年错过的", "大雨"]),
        Line(text: "原来你也在这里", rule: ["原来你也在", "这里"], cut: ["原来你也在", "这里"]),
        Line(text: "终于等到你", rule: ["终于等到你"], cut: ["终于等到你"]),
        Line(text: "我的你的他的谁的她的", rule: ["我的", "你的", "他的", "谁的", "她的"], cut: ["我的", "你的", "他的", "谁的", "她的"]),
        Line(text: "说过了再见", rule: ["说过了", "再见"], cut: ["说过了", "再见"]),
        Line(text: "爱了很久", rule: ["爱了", "很久"], cut: ["爱了", "很久"]),
        Line(text: "十年", rule: ["十年"], cut: ["十年"]),
        Line(text: "勇气", rule: ["勇气"], cut: ["勇气"]),
        Line(text: "后来", rule: ["后来"], cut: ["后来"]),
        Line(text: "小幸运", rule: ["小幸运"], cut: ["小幸运"]),
        Line(text: "明天你好", rule: ["明天你好"], cut: ["明天你好"]),
        Line(text: "我怀念的", rule: ["我怀念的"], cut: ["我怀念的"]),
        Line(text: "「你是我的眼」", rule: ["「你是", "我的", "眼」"], cut: ["「你是", "我的眼」"]),
        Line(text: "（你是我的眼）", rule: ["（你是", "我的", "眼）"], cut: ["（你是", "我的眼）"]),
        Line(text: "「他走了以后我才明白」", rule: ["「他走了", "以后我才明白」"], cut: ["「他走了", "以后我才明白」"]),
    ]
}
#endif
