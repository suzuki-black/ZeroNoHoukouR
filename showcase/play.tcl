# 真 零の咆哮の遊び方の判断(TurboRShowcase のアダプタ。作者の「魅せるプレイ動画の依頼」 の 3 章)。
# on_frame が毎フレーム(ゲームの 1 コマ = 30 fps)の押すキー(名前の並び)を返す。状態は scenes.tcl の on_read が読んだもの。
#
# ★ROM には手を入れない。無敵も設定メニューも使わない(本当に当てて、本当に避ける)。耐久 1 なので被弾 = ミス。
# ★失敗(被弾)は共通部が巻き戻してやり直す。on_fail で当たった所を覚え、次はそこへ近づかない。
# ★キー: 矢印 = 移動(1 コマ 3 ドット)、SPACE = 撃つ(押しっぱなしで連射)、
#   M = B ボタン。SPACE を押したまま M = 宙返り(16 コマ当たらない。冷却 45 コマ)、SPACE を離して M = メガクラッシュ。

if {![info exists ::ARG(dbg)]} { set ::ARG(dbg) 0 }
set ::H 12; set ::SP 3
set ::prev_dir {0 0}; set ::seed 1; set ::haz {}; set ::hazn {}; set ::now 0
set ::mprev 0; set ::bombed {}; set ::looped {}; set ::jammed 0; set ::fframe 0; set ::bomb_hold 0

proc rnd01 {k} { return [expr {(($::seed * 1103515245 + $k * 12345 + int([machine_info time] * 7)) & 0x7FFF) / 32768.0}] }

# 候補の動き(dx dy を hold コマ続けてから止まる)の点。当たる見込みなら大きく下げる
proc sim_score {dx dy hold gx gy} {
    set px $::px; set py $::py
    set worst 999.0; set hitk 0; set hz 0.0
    set xmin 8; set ymin $::pymin
    for {set k 1} {$k <= $::H} {incr k} {
        if {$k <= $hold} {
            set px [expr {$px + $dx * $::SP}]; set py [expr {$py + $dy * $::SP}]
            if {$px < $xmin} { set px $xmin } elseif {$px > 240} { set px 240 }
            if {$py < $ymin} { set py $ymin } elseif {$py > 196} { set py 196 }
        }
        set m [expr {$k <= 4 ? 1.5 : 3.0}]
        foreach b $::thr {
            lassign $b bx by bvx bvy tol
            set ex [expr {abs($bx + $bvx * $k - $px)}]; set ey [expr {abs($by + $bvy * $k - $py)}]
            if {$ex < $tol + $m && $ey < $tol + $m} { if {!$hitk} { set hitk $k }; break }
            set d [expr {$ex + $ey - 2 * $tol}]
            if {$d < $worst} { set worst $d }
        }
        set tk [expr {$::now + $k / 30.0}]
        foreach h $::hazn {
            lassign $h ht hx hy hr
            if {abs($tk - $ht) < 0.6} {
                set dd [expr {$hr - abs($px - $hx) - abs($py - $hy)}]
                if {$dd > 0} { set hz [expr {$hz + $dd * 6}] }
            }
        }
        if {$hitk} break
    }
    set s [expr {-abs($px - $gx) * 0.6 - abs($py - $gy) * 0.9}]
    if {$hitk} { set s [expr {$s - 2000 + $hitk * 80}] }
    set s [expr {$s - $hz}]
    if {$worst < 3} { set s [expr {$s - (3 - $worst) * 4}] }   ;# すれすれは見せ場だが、余裕の無さすぎは少し嫌う
    return [list $s $hitk]
}

# 狙う所(自機の左上の目標)
proc goal {} {
    set t [machine_info time]
    set gx [expr {120 + 70 * sin($t * 0.31 + $::seed)}]
    set gy [expr {150 + 26 * sin($t * 0.19 + $::seed * 0.7)}]  ;# 前に出る・下がるの緩急
    # 増槽は取りに行く
    foreach it $::itm { lassign $it ix iy; if {$iy > 20 && $iy < 200} { return [list $ix [expr {$iy < 110 ? 110 : $iy}]] } }
    if {[llength $::mbt]} {
        # 中ボス: 真下(少し離れて)から撃つ
        lassign $::mbt mx my
        set gx $mx; set gy [expr {$my + 72 > 185 ? 185 : ($my + 72 < 110 ? 110 : $my + 72)}]
    } elseif {[llength $::tur]} {
        # 戦艦: いちばん下(近い)の砲台の真下から撃つ
        set best {}; set by -999
        foreach u $::tur { lassign $u ux uy; if {$uy > -8 && $uy < 170 && $uy > $by} { set by $uy; set best $u } }
        if {[llength $best]} { lassign $best ux uy; set gx $ux; set gy [expr {$uy + 70 > 185 ? 185 : ($uy + 70 < 120 ? 120 : $uy + 70)}] }
    } elseif {[llength $::ene]} {
        # 敵機: 画面に入って、自機より上にいるもののうち、いちばん近い(下の)ものの真下へ
        set best {}; set by -999
        foreach e $::ene { lassign $e ex ey; if {$ey > 0 && $ey < $::py - 24 && $ey > $by} { set by $ey; set best $e } }
        if {[llength $best]} { lassign $best ex ey evx; set gx [expr {$ex + $evx * 6}] }
    }
    if {$gx < 12} { set gx 12 } elseif {$gx > 228} { set gx 228 }
    return [list $gx $gy]
}

proc on_frame {} {
    if {$::scene != 2 || $::pause} { set ::mprev 0; return {} }
    prune_future
    set ::now [machine_info time]
    set ::hazn {}
    foreach h $::haz { if {abs([lindex $h 0] - $::now) < 1.2} { lappend ::hazn $h } }
    set keys {}
    # メガクラッシュ: 離した SPACE で M を 1 コマ(押しっぱなしにしない)
    if {$::bomb_hold} { incr ::bomb_hold -1; set ::mprev [expr {$::bomb_hold > 0}]; return [expr {$::bomb_hold > 0 ? {M} : {}}] }
    lassign [goal] gx gy
    set bestS -1e9; set bestD {0 0}; set bestK 0
    foreach dx {-1 0 1} {
        foreach dy {-1 0 1} {
            foreach hold {8 3} {
                if {$dx == 0 && $dy == 0 && $hold == 3} continue
                lassign [sim_score $dx $dy $hold $gx $gy] s hk
                if {[list $dx $dy] eq $::prev_dir} { set s [expr {$s + 5}] }   ;# 小刻みに震えない
                set s [expr {$s + [rnd01 [expr {$dx * 3 + $dy + $hold}]] * 2}]
                if {$s > $bestS} { set bestS $s; set bestD [list $dx $dy]; set bestK $hk }
            }
        }
    }
    set ::prev_dir $bestD
    lassign $bestD dx dy
    if {$dx < 0} { lappend keys LEFT } elseif {$dx > 0} { lappend keys RIGHT }
    if {$dy < 0} { lappend keys UP } elseif {$dy > 0} { lappend keys DOWN }
    set fire 1
    # 逃げ場が無い(どの動きも 3 コマ以内に当たる)→ 宙返りでくぐる
    if {$bestK && $bestK <= 3 && !$::loop_t && !$::loop_cd && !$::mprev && $::crush_t == 0} {
        lappend keys SPACE M; set ::mprev 1; trs_log "LOOP [scene_now] at=($::px,$::py) thr=[llength $::thr]"; incr ::fframe; return $keys
    }
    # 見せる宙返り: 弾が 4〜8 コマ先に自機の所を通る(くぐって見せる)。面ごとに 2 回まで
    if {!$::loop_t && !$::loop_cd && !$::mprev && !$::crush_t && $::st < 5 && [loops_in $::st] < 2 && [bullet_crossing]} {
        lappend ::looped [list $::st $::now]
        lappend keys SPACE M; set ::mprev 1; trs_log "LOOP(show) [scene_now] at=($::px,$::py)"; incr ::fframe; return $keys
    }
    # ボム: 画面が弾で埋まった・戦艦で 1 回は見せる(警報の間は出ない)
    set sc [scene_now]
    if {$::crush && !$::alert && !$::crush_t && !$::loop_t && !$::mprev} {
        set want 0
        # 面ごとに 1 回の見せ場: 戦艦で弾が 10 発以上(残りは非常用にとっておく)
        if {$::phase && ![count_in $::bombed $::st] && [llength $::thr] >= 10} { set want 1 }
        # 非常用: 逃げ場が無く、宙返りも冷えていない
        if {$bestK && $bestK <= 2 && ($::loop_cd || $::loop_t)} { set want 1 }
        set jam 0
        if {$::st == 4 && $::mb == 1 && !$::jammed && $::seq == 2 && $::mbhp > 0 && [llength $::thr] >= 6} { set want 1; set jam 1 }
        if {$want} { if {!$jam} { lappend ::bombed [list $::st $::now] } else { set ::jammed $::now }; set ::bomb_hold 2; set ::mprev 1; trs_log "BOMB $sc thr=[llength $::thr] crush=$::crush"; return [lsearch -all -inline -not $keys SPACE] }
    }
    if {$fire} { lappend keys SPACE }
    set ::mprev 0
    if {$::ARG(dbg) && !($::fframe % 15)} { trs_log "D $sc p=($::px,$::py) g=([format %.0f $gx],[format %.0f $gy]) thr=[llength $::thr] ene=[llength $::ene] tur=[llength $::tur] k=$keys" }
    incr ::fframe
    return $keys
}

# 被弾したとき(共通部が巻き戻す前に呼ぶ): その時刻と位置を覚え、次はそこへ近づかない(やり直すほど広く)
proc on_fail {t retry} {
    set r [expr {14 + 4 * ($retry > 6 ? 6 : $retry)}]
    lappend ::haz [list [expr {$t - 1 / 30.0}] $::px $::py $r]
    trs_log "  at=($::px,$::py) thr=[llength $::thr] [scene_now]"
    incr ::seed
}

proc count_in {l st} { set n 0; foreach x $l { if {[lindex $x 0] == $st} { incr n } }; return $n }
proc loops_in {st} { return [count_in $::looped $st] }
# 巻き戻したら(時刻が戻ったら)、その先で使ったボム・宙返りの記録を捨てる(ゲームの方は戻っている)
set ::last_t 0
proc prune_future {} {
    set t [machine_info time]
    if {$t < $::last_t} {
        foreach v {bombed looped} { set k {}; foreach x [set ::$v] { if {[lindex $x 1] < $t} { lappend k $x } }; set ::$v $k }
        if {$::jammed > $t} { set ::jammed 0 }
    }
    set ::last_t $t
}
# 敵弾が 4〜8 コマ先に、今の自機の位置を通るか(宙返りで弾が下を抜けるところを見せる)
proc bullet_crossing {} {
    foreach b $::thr {
        lassign $b bx by bvx bvy tol
        if {$tol > 6} continue
        for {set k 4} {$k <= 8} {incr k} {
            if {abs($bx + $bvx * $k - $::px) < $tol && abs($by + $bvy * $k - $::py) < $tol} { return 1 }
        }
    }
    return 0
}
