# 真 零の咆哮の「確かめること」(作者の「魅せるプレイ動画の依頼」 5 章)。trshow audit がリプレイを巻き戻しなしで流して数える。
# 被弾・残機・無敵・中ボス(倒したか・長さ・手負い)・パワーアップ・ボム・電探妨害・宙返り・撃沈・張り付き

array set ::au {frames 0 invinc 0 edge 0 floor 0 loops 0 jam 0 hits0 -1 lives0 -1 minlives 99 maxhits 0}
set ::au_mb {}; set ::au_mb_t0 0; set ::au_mb_last -1; set ::au_mb_hp0 0; set ::au_hurt 0
set ::au_pwr {}; set ::au_pwr_prev 0; set ::au_crush_prev -1; set ::au_bombs {}; set ::au_sinks {}
set ::au_prev_seq -1; set ::au_prev_dmode 0; set ::au_prev_loop 0; set ::au_prev_jam 0
set ::au_edge_run 0; set ::au_floor_run 0; set ::au_scenes {}
proc audit_frame {} {
    set sc [scene_now]
    if {[lindex $::au_scenes end] ne $sc} { lappend ::au_scenes $sc }
    if {$::scene != 2} return
    set t [machine_info time]
    incr ::au(frames)
    if {$::au(hits0) < 0} { set ::au(hits0) $::hits; set ::au(lives0) $::lives }
    if {$::hits - $::au(hits0) > $::au(maxhits)} { set ::au(maxhits) [expr {$::hits - $::au(hits0)}]; trs_log "AUDIT HIT $sc at=($::px,$::py)" }
    if {$::lives < $::au(minlives)} { set ::au(minlives) $::lives }
    if {[rd8 [sym g_invinc]]} { incr ::au(invinc) }
    # 中ボス: 出てから(seq 2)の長さ、最後に読んだ耐久、手負い(半分を切った)
    if {$::seq == 2 && $::au_prev_seq != 2} { set ::au_mb_t0 $t; set ::au_mb_hp0 0; set ::au_hurt 0 }
    if {$::seq == 2 && $::mbhp >= 0} {
        if {$::mbhp > $::au_mb_hp0} { set ::au_mb_hp0 $::mbhp }
        if {$::au_mb_hp0 && $::mbhp > 0 && $::mbhp * 2 < $::au_mb_hp0} { incr ::au_hurt }
        set ::au_mb_last $::mbhp
    }
    if {$::seq != 2 && $::au_prev_seq == 2} {
        lappend ::au_mb "st[expr {$::st + 1}]:[expr {$::au_mb_last == 0 ? "KILL" : "LEFT(hp=$::au_mb_last)"}]:[format %.0f [expr {$t - $::au_mb_t0}]]s:hurt=[format %.1f [expr {$::au_hurt / 30.0}]]s"
        set ::au_mb_last -1
    }
    set ::au_prev_seq $::seq
    # パワーアップ
    if {$::pwr > $::au_pwr_prev} { lappend ::au_pwr "st[expr {$::st + 1}]:pwr$::pwr@[format %.0f $t]" }
    set ::au_pwr_prev $::pwr
    # ボム(残りが減った)と電探妨害(g_jam_t が立った)
    if {$::au_crush_prev >= 0 && $::crush < $::au_crush_prev && $::st < 5} { lappend ::au_bombs "st[expr {$::st + 1}]/[lindex [split $sc /] 1]@[format %.0f $t]" }
    set ::au_crush_prev $::crush   ;# ★最終面の頭の投棄(ボムが 0 になる)は使ったのではないので数えない(上の st < 5)
    set j [rd8 [sym g_jam_t]]
    if {$j && !$::au_prev_jam} { incr ::au(jam) }
    set ::au_prev_jam $j
    # 宙返り
    if {$::loop_t && !$::au_prev_loop} { incr ::au(loops) }
    set ::au_prev_loop $::loop_t
    # 撃沈
    if {$::dmode && !$::au_prev_dmode} { lappend ::au_sinks "st[expr {$::st + 1}]@[format %.0f $t]" }
    set ::au_prev_dmode $::dmode
    # 張り付き: 左右の端・下の端に 2 秒(60 コマ)続けて
    if {!$::dmode && ($::px <= 9 || $::px >= 239)} { incr ::au_edge_run } else { set ::au_edge_run 0 }
    if {$::au_edge_run == 60} { incr ::au(edge); trs_log "AUDIT edge-stick $sc x=$::px" }
    if {!$::dmode && $::py >= 195} { incr ::au_floor_run } else { set ::au_floor_run 0 }
    if {$::au_floor_run == 60} { incr ::au(floor); trs_log "AUDIT floor-stick $sc y=$::py" }
}

proc audit_summary {} {
    trs_log "AUDIT scenes: $::au_scenes"
    trs_log "AUDIT midboss: $::au_mb"
    trs_log "AUDIT powerups: $::au_pwr"
    trs_log "AUDIT bombs: $::au_bombs jam=$::au(jam) loops=$::au(loops)"
    trs_log "AUDIT sinks: $::au_sinks"
    trs_log "AUDIT frames=$::au(frames) hits=$::au(maxhits) lives=$::au(lives0)->$::au(minlives) invinc_frames=$::au(invinc) edge=$::au(edge) floor=$::au(floor)"
    set kills 0; foreach m $::au_mb { if {[string match *KILL* $m]} { incr kills } }
    set bst {}; foreach b $::au_bombs { lappend bst [string range [lindex [split $b /] 0] 2 end] }
    set nob {}; foreach s {1 2 3 4} { if {[lsearch $bst $s] < 0} { lappend nob $s } }
    trs_log "AUDIT CHECK no-hit: [expr {$::au(maxhits) == 0 && $::au(minlives) >= $::au(lives0) ? "OK" : "NG"}]"
    trs_log "AUDIT CHECK invinc-off: [expr {$::au(invinc) ? "NG ($::au(invinc) frames)" : "OK"}]"
    trs_log "AUDIT CHECK midboss-killed-5: [expr {$kills == 5 ? "OK" : "NG ($kills)"}]"
    trs_log "AUDIT CHECK sinks-5: [expr {[llength $::au_sinks] == 5 ? "OK" : "NG ([llength $::au_sinks])"}]"
    trs_log "AUDIT CHECK powerup-3: [expr {$::au_pwr_prev >= 3 || [string match *pwr3* $::au_pwr] ? "OK" : "NG"}]"
    trs_log "AUDIT CHECK bomb-each-stage1-4: [expr {[llength $nob] ? "NG missing=$nob" : "OK"}]"
    trs_log "AUDIT CHECK jammed-shown: [expr {$::au(jam) ? "OK" : "NG"}]"
    trs_log "AUDIT CHECK loop-shown: [expr {$::au(loops) ? "OK ($::au(loops))" : "NG"}]"
    trs_log "AUDIT CHECK ending-ranking: [expr {[lsearch $::au_scenes ranking] >= 0 ? "OK" : ([lsearch $::au_scenes ending] >= 0 ? "ending only" : "NG")}]"
}
