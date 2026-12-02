# 真 零の咆哮の場面と失敗の条件(TurboRShowcase のアダプタ)。
# ゲームの変数を毎フレーム読み(on_read)、場面(scene_now / scene_name)、失敗(trs_failed)を返す。
#
# ★座標はすべて「16x16 の左上」にそろえる(自機 g_player_x/y と同じ。エンティティの当たりもこの規約で ±tol)。
#   背景に描く弾(4x4 の四角)は、当たりの式を左上どうしの ±tol に直して入れる。

# ---- 毎フレームの読み出し ----
set ::hits 0; set ::was_hits 0; set ::lives 0; set ::was_lives 0
proc on_read {} {
    set ::was_hits $::hits; set ::was_lives $::lives
    set ::scene [rd8 [sym g_scene]]; set ::st [rd8 [sym curstage]]
    set ::seq [rd8 [osym res seq]]; set ::phase [rd8 [osym res phase]]; set ::dmode [rd8 [osym res dmode]]
    set ::mb [rd8 [sym g_mb]]; set ::alert [rd8 [sym g_alert]]
    set ::crush [rd8 [sym g_crush]]; set ::crush_t [rd8 [sym g_crush_t]]
    set ::loop_t [rd8 [sym g_loop_t]]; set ::loop_cd [rd8 [sym g_loop_cd]]
    set ::pwr [rd8 [sym g_pwr]]; set ::lives [rd8 [sym g_lives]]; set ::php [rd8 [sym g_php]]
    set ::hits [rd8 [sym g_playerhit]]; set ::pinv [rd8 [sym g_pinv]]; set ::hitstop [rd8 [sym g_hitstop]]
    set ::px [rd8 [sym g_player_x]]; set ::py [rd8 [sym g_player_y]]; set ::pymin [rd8 [sym g_py_min]]
    set ::cam [rd16 [osym res cam]]; set ::pause [rd8 [sym g_pause]]
    if {$::scene != 2} { set ::thr {}; set ::ene {}; set ::itm {}; set ::tur {}; return }
    read_pool
    read_aa
    read_bg_bullets
    read_mb
}

# 中ボスの胴体(体当たりで被弾)と、狙う所 ::mbt {x y}(自機の左上の規約)。オーバレイの変数なので中ボスの間だけ読む
set ::mbt {}; set ::mbhp -1
proc read_mb {} {
    set ::mbt {}; set ::mbhp -1
    if {$::mb != 1 || $::seq != 2} return
    switch -- $::st {
        0 { set bx [rds16 [osym mb1 bx]]; set by [rds16 [osym mb1 by]]; set ::mbhp [rd16 [osym mb1 hp]]
            lappend ::thr [list [expr {$bx + 24}] [expr {$by + 24}] 0 0 12]; set ::mbt [list [expr {$bx + 24}] [expr {$by + 24}]] }
        1 { set cx [expr {[rds16 [osym pby qx]] >> 2}]; set cy [expr {[rds16 [osym pby qy]] >> 2}]; set ::mbhp [rd16 [osym pby hp]]
            set alt [rd8 [osym pby alt]]
            if {$alt < 20} { lappend ::thr [list [expr {$cx - 8}] [expr {$cy - 8}] 0 0 12] }
            if {$alt < 32} { set ::mbt [list [expr {$cx - 8}] [expr {$cy - 8}]] } }
        2 { binary scan [rdblk [osym dd hp] 4] susu h0 h1; set ::mbhp [expr {$h0 + $h1}] }
        3 { set cx [rds16 [osym he cx]]; set cy [rds16 [osym he cy]]; set g [rd8 [osym he gone]]
            binary scan [rdblk [osym he hp] 4] susu h0 h1
            # ★1 機目が落ちると、残った機の耐久を hp[0] へ写して gone = 2 にする(落ちた側の hp[1] は古い値のまま残る)。
            #   落ちていない機の耐久だけを足す(足していた間は、倒したのに「耐久 42 で去った」と数えた)
            set ::mbhp [expr {(($g & 1) ? 0 : $h0) + (($g & 2) ? 0 : $h1)}]
            if {!($g & 1)} { lappend ::thr [list [expr {$cx - 8}] [expr {$cy - 8}] 0 0 12]; set ::mbt [list [expr {$cx - 8}] [expr {$cy - 8}]] }
            if {!($g & 2) && ![rd8 [osym he solo]]} {
                set lx [expr {256 - $cx}]; set ly [expr {212 - $cy}]
                lappend ::thr [list [expr {$lx - 8}] [expr {$ly - 8}] 0 0 12]
                if {![llength $::mbt]} { set ::mbt [list [expr {$lx - 8}] [expr {$ly - 8}]] } } }
        4 { set ::mbhp [rd16 [osym p61 hp]]; set ::mbt [list [expr {[rds16 [osym p61 cx]] - 8}] [expr {[rds16 [osym p61 cy]] - 8}]] }
    }
}

# 対空砲(エンティティではない。hot.c の aa_update が毎フレーム作る「見えている対空砲」の表。座標は砲の中心)
proc read_aa {} {
    if {!$::phase} return
    set n [rd8 [sym aa_nvis]]
    if {!$n} return
    binary scan [rdblk [sym aa_vis_i] $n] cu* idx
    binary scan [rdblk [sym aa_vis_sx] [expr {2 * $n}]] s* sx
    binary scan [rdblk [sym aa_vis_sy] [expr {2 * $n}]] s* sy
    binary scan [rdblk [sym aa_dead] 23] cu* dead
    for {set v 0} {$v < $n} {incr v} {
        if {[lindex $dead [lindex $idx $v]]} continue
        lappend ::tur [list [expr {[lindex $sx $v] - 8}] [expr {[lindex $sy $v] - 8}] 1 aa]
    }
}

# エンティティ(Entity 27B × 30。entity.h): active type x y vx vy ax ay w h color pat hidden hp team fire(2) ftimer coltab(2) shadow
set ::ET {NONE BOUNCER BULLET SHOOTER FIGHTER PLAYER TURRET EXPLOSION AABURST PURSUER SMISSILE COMBO SPARK PARKED ITEM}
proc read_pool {} {
    set ::thr {}; set ::ene {}; set ::itm {}; set ::tur {}
    set blk [rdblk [osym res pool] [expr {27 * 30}]]
    for {set i 0} {$i < 30} {incr i} {
        binary scan $blk @[expr {$i * 27}]cucusssssscucucucucucucu act ty x y vx vy ax ay w h col pat hid hp team
        if {!$act} continue
        switch -- $ty {
            2  { if {$team == 0} { lappend ::thr [list $x $y $vx $vy 6] } }
            8  { lappend ::thr [list $x $y $vx $vy 6] }
            4  - 9 { lappend ::thr [list $x $y $vx $vy 9]; lappend ::ene [list $x $y $vx $vy $hp] }
            10 { if {$ax >= 2} { lappend ::thr [list $x $y $vx $vy 9] } }
            6  { if {$hp} { lappend ::tur [list $x $y $hp] } }
            13 { lappend ::ene [list $x $y 0 0 1] }
            14 { lappend ::itm [list $x $y] }
        }
    }
}

# 背景に描く弾。0xEC00 の帯は場面で中身が違う:
#   中ボスの 1 面・4 面(hot_hb.c): 9B × 24 { qx qy(1/8 ドット) vx vy(1/8) on sx ry }。当たり: 四角の左上 x − 自機 x − 2 が 0..8
#   戦艦の弾幕(ovl_curtain.c): CBul 8B × 64 { x y(1/16) vx vy(1/16) alive col }。当たり: 左上どうし ±6
#   最終面: 位置情報(弾ではない。弾はエンティティを背景に描いている)
#   5 面の P-61(ovl_bgbul.c): 0xBC00(ページ 2 の窓の RAM = セグメント 5)に PB 9B × 48(hot_hb と同じ形)。当たり: 四角の中心と自機の中心が ±4
proc read_bg_bullets {} {
    if {$::mb == 1 && ($::st == 0 || $::st == 3)} {
        binary scan [rdblk 0xEC00 [expr {9 * 24}]] c* b
        for {set i 0} {$i < 24} {incr i} {
            set o [expr {$i * 9}]
            if {[lindex $b [expr {$o + 6}]] & 0xFF} {
                set qx [expr {([lindex $b $o] & 0xFF) | ([lindex $b [expr {$o+1}]] << 8)}]
                set qy [expr {([lindex $b [expr {$o+2}]] & 0xFF) | ([lindex $b [expr {$o+3}]] << 8)}]
                set bx [expr {($qx >> 3) - 6}]; set by [expr {($qy >> 3) - 6}]
                if {$bx < -16 || $bx > 260 || $by < -16 || $by > 216} continue   ;# ★初期化前の表(出てすぐのコマ)を拾わない
                lappend ::thr [list $bx $by [expr {[lindex $b [expr {$o+4}]] / 8.0}] [expr {[lindex $b [expr {$o+5}]] / 8.0}] 5]
            }
        }
    } elseif {$::mb == 1 && $::st == 4} {
        # ★0xBC00 はオーバレイの窓(ページ 2)の RAM。ゲームは処理の間だけ窓を RAM にするので、入力を読むコマに 0xBC00 を読むと
        #   カートリッジの ROM が見え、48 発の弾に見えた(5 面の中ボスで 18 回以上やり直して止まった。2026-12-02)。
        #   窓の RAM はマッパーのセグメント 5(ramexec.c の RAM_FREE_SEG2)なので、本体の RAM の通しの番地で読む
        binary scan [rdphys [expr {5 * 0x4000 + 0xBC00 - 0x8000}] [expr {9 * 48}]] c* b
        for {set i 0} {$i < 48} {incr i} {
            set o [expr {$i * 9}]
            if {[lindex $b [expr {$o + 6}]] & 0xFF} {
                set qx [expr {([lindex $b $o] & 0xFF) | ([lindex $b [expr {$o+1}]] << 8)}]
                set qy [expr {([lindex $b [expr {$o+2}]] & 0xFF) | ([lindex $b [expr {$o+3}]] << 8)}]
                set bx [expr {($qx >> 3) - 6}]; set by [expr {($qy >> 3) - 6}]
                if {$bx < -16 || $bx > 260 || $by < -16 || $by > 216} continue   ;# ★初期化前の表(出てすぐのコマ)を拾わない
                lappend ::thr [list $bx $by [expr {[lindex $b [expr {$o+4}]] / 8.0}] [expr {[lindex $b [expr {$o+5}]] / 8.0}] 5]
            }
        }
    } elseif {$::st != 5 && $::mb != 1 && [rd8 [sym g_cbul_live]]} {
        set blk [rdblk 0xEC00 [expr {8 * 64}]]
        for {set i 0} {$i < 64} {incr i} {
            binary scan $blk @[expr {$i * 8}]sscccu x y vx vy alive
            if {$alive} { lappend ::thr [list [expr {$x >> 4}] [expr {$y >> 4}] [expr {$vx / 16.0}] [expr {$vy / 16.0}] 6] }
        }
    }
}

# ---- 場面 ----
# g_scene: 0 タイトル 1 設定 2 面 3 エンディング 4 ランキング。面の中は seq(海1 → フェード → 中ボス → 海2 → フェード → 警報 → 艦)
set ::SEQ {sea1 fade1 boss sea2 fade2 alert ship}
proc scene_now {} {
    switch -- $::scene { 0 { return title } 1 { return config } 3 { return ending } 4 { return ranking } }
    if {$::scene != 2} { return "scene$::scene" }
    set s [expr {$::st + 1}]
    if {$::st == 5} { return "$s/final" }
    if {$::dmode} { return "$s/sink" }
    set q [lindex $::SEQ $::seq]
    if {$q eq "ship" && !$::phase} { set q approach }
    return "$s/$q"
}
array set ::STAGE_NAME {1 {STAGE 1 Bismarck} 2 {STAGE 2 空母} 3 {STAGE 3 Hood} 4 {STAGE 4 双子艦} 5 {STAGE 5 Iowa} 6 {FINAL XB-19}}
array set ::PART_NAME {sea1 海1 fade1 中ボスの前 boss 中ボス sea2 海2 fade2 警報の前 alert 警報 approach 艦へ ship 戦艦 sink 撃沈 final 最終面}
proc scene_name {sc} {
    switch -- $sc { title { return タイトル } config { return 設定 } ending { return エンディング } ranking { return ランキング } }
    lassign [split $sc /] s p
    if {![info exists ::STAGE_NAME($s)]} { return $sc }
    return "$::STAGE_NAME($s) [expr {[info exists ::PART_NAME($p)] ? $::PART_NAME($p) : $p}]"
}

# ---- 失敗: 残機が減った(被弾の取りこぼしの保険) ----
proc trs_failed {} {
    if {$::scene != 2} { return "" }
    # 被弾は on_start の ent_player_hit のブレークポイントで戻す(ここで g_playerhit を見ると、戻した後の値の減りまで拾う)
    if {$::lives < $::was_lives} { return "life lost [scene_now]" }
    return ""
}

# ---- 被弾の瞬間に巻き戻す ----
# ★被弾するとゲームは同じコマの中で撃墜 → 面のやり直しまで進める(沈む演出の間は入力を読まない)。毎フレームの読み出しで
#   g_playerhit の増えを見てからでは、面の頭に戻った後になり、1.5 秒戻しても被弾の前に戻れなかった(2026-11-29)。
#   被弾の処理 ent_player_hit の入口で、当たりになる条件(被弾直後の無敵・設定の無敵・宙返り中でない)なら、その場で戻す。
proc on_start {} { debug set_bp [sym ent_player_hit] {} zh_hit }
proc zh_hit {} {
    if {$::TRS(mode) ne "search" || !$::TRS(autoplay) || $::TRS(done)} return
    if {[rd8 [sym g_pinv]] || [rd8 [sym g_invinc]] || [rd8 [sym g_loop_t]]} return
    set ::px [rd8 [sym g_player_x]]; set ::py [rd8 [sym g_player_y]]
    trs_fail "hit [scene_now] at=($::px,$::py)"
}
