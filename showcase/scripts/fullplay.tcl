# fullplay — タイトルから 1〜5 面・最終面・エンディング(スタッフロール)・ネームエントリー・ランキングまで(作者の「魅せるプレイ動画の依頼」)。
#   trshow run ~/work/ZeroNoHoukouR fullplay(名前の既定は YOU。--set name=ABC で変える)
#   調べもの: --set stop=ending でエンディングに入ったところで止める

proc script_main {} {
    trs_chapter "タイトル"
    trs_wait_until {[machine_info time] > 8}
    trs_tap SPACE
    trs_wait_until {$::scene == 2} 60
    trs_autoplay 1
    set cur -1; set part ""
    while {$::scene == 2} {
        # ★面の頭(海 1)から中ボスまでは 6 秒ほどしかない。YouTube は 10 秒未満のチャプターがあるとチャプターを出さないので、
        #   面の頭のチャプターに中ボスまで含める(2026-11-29)
        if {$::st != $cur} { set cur $::st; trs_chapter "$::STAGE_NAME([expr {$cur + 1}])[expr {$cur < 5 ? { 中ボス} : {}}]" }
        set p [lindex [split [scene_now] /] 1]
        if {$p ne $part} {
            if {$p eq "alert" && $cur < 5} { trs_chapter "$::STAGE_NAME([expr {$cur + 1}]) 戦艦" }
            set part $p
        }
        yield
    }
    trs_autoplay 0
    trs_chapter "エンディング"
    if {[info exists ::ARG(stop)] && $::ARG(stop) eq "ending"} { trs_hold_for 5; return }
    # スタッフロールは飛ばさない(キーを押さない)。ランキング(ネームエントリー)まで待つ
    trs_wait_until {$::scene == 4} 600
    trs_chapter "ネームエントリー"
    name_entry [expr {[info exists ::ARG(name)] ? $::ARG(name) : "YOU"}]   ;# 作者の指定(2026-11-29)
    # 新しい行が赤く点滅するところを見せる
    trs_hold_for 8
}

# ←→ でゆっくり 1 文字ずつ選ぶ(最初の字は A。押し続けの連続送りは使わない)
proc name_entry {name} {
    trs_hold_for 2.5
    set code 0
    foreach ch [split [string toupper $name] ""] {
        set want [expr {[scan $ch %c] - 65}]
        set fwd [expr {($want - $code + 27) % 27}]
        set key [expr {$fwd <= 13 ? "RIGHT" : "LEFT"}]
        set n [expr {$fwd <= 13 ? $fwd : 27 - $fwd}]
        for {set i 0} {$i < $n} {incr i} { trs_press $key 4; trs_frame_wait 6 }
        trs_hold_for 0.5
        trs_press SPACE 4
        set code $want
        trs_hold_for 0.6
    }
}
