# 真 零の咆哮(ZeroNoHoukouR)の TurboRShowcase のアダプタ(~/work/TurboRShowcase。作者の「魅せるプレイ動画の依頼」)。
# bin/trshow がこのファイルの trs_game の行を読んで openMSX を起動する(Tcl の中でも同じ値が ::GAME に入る)。
trs_game name     ZeroNoHoukouR
# 作者の吸い出した BIOS で組んだ 512K の FS-A1ST(作者の実機と同じ。これまでの検証もこれ)
trs_game machine  My_FS-A1ST_512K
trs_game rom      GAME.ROM
trs_game romtype  ASCII8
trs_game build    make
# 番地の表: 常駐部の大域(map:)と、常駐部の static(ovl:res: — scene_stage.c の seq・phase・dmode、entity.c の pool など)、
# 中ボスのオーバレイの static(mb1 = 1 面 Fw 200 / pby = 2 面 / dd = 3 面 駆逐艦 / he = 4 面 He 111 / p61 = 5 面)
trs_game syms     map:build/rom.map ovl:res:build/rom.map ovl:mb1:build/ovl8.map ovl:pby:build/ovl9.map ovl:he:build/ovl10.map ovl:dd:build/ovl11.map ovl:p61:build/ovl12.map
# 毎フレームの判断をする所: ゲームが入力を読む関数(面のループ・デモ・結果画面・エンディング・ランキングのどこでも呼ばれる)
trs_game frame    input_poll
