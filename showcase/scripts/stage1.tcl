# stage1 — 試しの台本: タイトルから 1 面を通し、結果画面を抜けて 2 面に入ったところで止める(遊び方を育てる用。録画には使わない)。
#   trshow search ~/work/ZeroNoHoukouR stage1 --set dbg=1

proc script_main {} {
    trs_chapter "タイトル"
    trs_wait_until {[machine_info time] > 8}
    trs_tap SPACE
    trs_wait_until {$::scene == 2} 60
    trs_chapter "STAGE 1"
    trs_autoplay 1
    # 結果画面(撃破!!)はキー待ち。遊び方は面の外ではキーを出さないので、台本が SPACE で抜ける
    while {!($::scene == 2 && $::st >= 1)} {
        if {$::scene == 3} break
        yield
    }
    trs_autoplay 0
}
