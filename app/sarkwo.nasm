; SPDX-License-Identifier: Apache-2.0
; Copyright 2026 Johannes Möller, Syhra
; Sarkwo for the Ensemble 1.2 / GeoWorks 1.28 profile.
; Language: lang.inc is empty for German and holds "%define LANG_EN 1" for
; an English edition; build.sh writes it.
;
; Rules (after the iPad puzzle game SARKWO): a track of straight lines with
; junctions and dead ends. Coloured balls sit on the track, small dots of the
; same colours mark their targets. A push in one direction moves ALL balls at
; the same time, each straight on as far as it can (details at push_dir and in
; tools/rules.py). Goal: every ball on its own dot; every push that moves
; something is one move. The 80 levels come from tools/gen_levels.py
; (app/levels.inc) with their minimal number of pushes.
;
; Built on GeoArrows 1.2 (JMGeithain/geoworks-1-geoarrows): info dialog,
; help window, menus, toolbar and progress file come from there
; (tools/postbuild.pl).
;
; UNVERIFIED ASSUMPTIONS (not covered by the SDK's ABI inventory):
;  * TimerSleep (kernel 184, AX = ticks) is used between the frames of the
;    rolling ball inside the click handler, as in GeoArrows.
;  * Progress file: register sequences from Schnecke/GeoArrows (kernel 76
;    with AX=0, FileSetCurrentPath "STATE", FileOpen/Create/Read/Write/Close).
;  * As in Snake, Net and GeoArrows, the code resource is writable and stays
;    resident, so the game state lives in CS-relative variables at the end.
;  * Circles are drawn as one-pixel GrFillRect rows (no ellipse fill in the
;    ABI inventory).
; ---------------------------------------------------------------------------
; Lesehilfe (deutsch, ergaenzt): Wie bei Net besitzt der Prozess nur den
; Info-Dialog, das Spiel selbst ist ein Vis-Objekt (Tabelle vis_class_table:
; Zeichnen, Expose, Tasten, Maus, Menuepunkte
; erstes/voriges/naechstes/hoechstes Level, Neustart, Zug zurueck). VIS_ENTER
; sichert DS:SI des Objekts in V_ODS/V_OSI und stellt DS auf die Prozessdaten;
; vis_ret/vis_super stellen beides wieder her. Der Zustand steht CS-relativ am
; Dateiende: links[] traegt je Punkt die Bahnenden als Bits (1 rechts, 2 oben,
; 4 links, 8 unten), occ[] die Kugelnummer+1 auf einem Punkt (0 = frei), tgt[]
; ebenso das Ziel. bpos/bcol/tpos sind Position, Farbe und Ziel je Kugel.
; start_level liest ein Level aus levels.inc, push_dir ist der eigentliche
; Schub mit Animation, after_move prueft den Gewinn, undo holt die Positionen
; vor dem letzten Schub zurueck.
; ---------------------------------------------------------------------------
%include "ensemble12.inc"
%include "lang.inc"
%define PROCESS_CLASS 0x40
%define FONT_TITLE 0x0202           ; Berkeley
%define FONT_UI    0x0A00           ; Bison
%define OX 16                       ; board area
%define OY 44
%define BAW 360
%define BAH 300
%define PX 392                      ; side panel
%define VIEW_W 640                  ; build.sh, project.json
%define VIEW_H 360
%define MAXW 13
%define MAXH 10
%define MAXN MAXW*MAXH
%define MAXB 5
%define MAXPITCH 48
%define UMAX 60                     ; undo entries (MAXB bytes each)
%define PADC 28                     ; arrow pad in the panel
%define PADX PX+80
%define PADY OY+204
%define NLEVELS 80                  ; app/levels.inc checks it
%define SAVELEN 6+NLEVELS

; Colours (GEOS default palette)
%define C_BLACK  0
%define C_DGREY  8
%define C_WHITE  15

; Process data, same layout as the SDK application template / GeoArrows.
%define V_WIN     0xAE
%define V_ODS     0xC0
%define V_OSI     0xC2
%define VIS_CLASS 0x100
%define V_FW   0xC4
%define V_FH   0xC6
%define V_WTAB 0xC8
%define V_INFO 0xCA
%define UI_RES   3
%define D_DLG    0xac          ; GenSummons "Info ueber Sarkwo" (postbuild.pl)
%define INFO_W   300
%define INFO_H   262
%define FONT_BERK 0x0202
%define C_DLG    7
%define VIS_RES   11
%define VIS_CHUNK 0x22

; VIS_ENTER/FILL wie in Net: Objektadresse sichern, DS auf die Prozessdaten
; stellen; Spielvariablen bleiben CS-relativ. FILL ist die Abkuerzung fuer
; fill_rect mit vier Konstanten.
%macro VIS_ENTER 0
 mov [es:V_ODS],ds
 mov [es:V_OSI],si
 push es
 pop ds
%endmacro

%macro FILL 4
 mov ax,%1
 mov bx,%2
 mov cx,%3
 mov dx,%4
 call fill_rect
%endmacro

G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0004, meta_attach
G1_METHOD 0x0057, view_closed
G1_METHOD 0x0049, info_exposed
G1_METHOD 0x007b, info_kbd
G1_METHOD 0x0c03, info_menu
G1_METHOD 0x0c04, info_ok
; Methodentabelle des Vis-Objekts: Nachrichtennummern und Handler in gleicher
; Reihenfolge. 0C10h..0C13h sind die Level-Menues, 0C20h/0C21h Neustart und
; Zug zurueck; die Nummern muessen zur Oberflaeche in postbuild.pl passen.
vis_class_table:
 db 'G1VISCLS'
 dw 10
 dw 0x2071,0x0049,0x007b,0x00c3
 dw 0x0c10,0x0c11,0x0c12,0x0c13
 dw 0x0c20,0x0c21
 dw vis_draw,vis_exposed,vis_kbd_char,vis_start_select
 dw m_first,m_prev,m_next,m_max
 dw m_restart,m_undo

; Prozess oeffnen/schliessen/anhaengen: V_WIN loeschen, damit vor dem ersten
; Zeichnen niemand malt, sonst an die Oberklasse weiter. view_closed
; unterscheidet per V_INFO, ob nur der Info-Dialog oder das Hauptfenster
; geschlossen wurde.
app_open:
 push es
 pop ds
 mov word [V_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

app_close:
 xor cx,cx
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_closed:
 cmp word [V_INFO],0
 je .main
 mov word [V_INFO],0
 jmp .super
.main:
 mov word [V_WIN],0
.super:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; ---------------------------------------------------------------- info dialog
; Taken over unchanged from GeoArrows 1.2 (Net 1.3, BeispielApp 2.4).
info_menu:
 mov word [V_INFO],1
 mov ax,0x4197                    ; MSG_GEN_INTERACTION_INITIATE
 mov si,D_DLG
 call info_ui_call
 retf

info_ok:
 retf

info_kbd:
 test dl,0x81
 jnz .pass
 cmp cl,0x1b                      ; ESC
 jne .pass
 cmp word [V_INFO],1
 jne .pass
 mov ax,0x419a                    ; MSG_GEN_INTERACTION_DISMISS
 mov si,D_DLG
 call info_ui_call
 retf
.pass:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

info_ui_call:
 push bx
 push di
 push ax
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle
 pop ax
 mov di,0x80c0
 KCALL 169                        ; ObjMessage (call)
 pop di
 pop bx
 ret

info_exposed:
 mov di,cx
 KCALL 211                        ; GrCreateState
 KCALL 446                        ; GrBeginUpdate
 call info_bounds
 call info_paint
 KCALL 447                        ; GrEndUpdate
 KCALL 212                        ; GrDestroyState
 retf

info_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                        ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [V_FW],cx
 mov [V_FH],dx
 ret

info_paint:
 mov al,C_DLG
 push di
 xor ah,ah
 KCALL 355                        ; GrSetAreaColor
 pop di
 xor ax,ax
 xor bx,bx
 mov cx,[V_FW]
 mov dx,[V_FH]
 push di
 KCALL 336                        ; GrFillRect
 pop di
 mov al,0
 push di
 xor ah,ah
 KCALL 359                        ; GrSetTextColor
 pop di
 mov si,info_tab
.l:
 mov al,[cs:si]
 or al,al
 jz .d
 mov bx,[cs:si+1]
 add si,3
 cmp al,1
 je .logo
 xor ah,ah
 push si
 push bx
 call info_font
 pop bx
 pop si
 call info_center
.skip:
 mov al,[cs:si]
 inc si
 or al,al
 jnz .skip
 jmp .l
.logo:
 push si
 mov ax,[V_FW]
 sub ax,72
 sar ax,1
 push di
 push ds
 push cs
 pop ds
 mov si,logo_bmp
 xor dx,dx
 xor cx,cx
 KCALL 326                        ; GrDrawBitmap
 pop ds
 pop di
 pop si
 jmp .l
.d:
 ret

info_font:
 push di
 mov bx,bw10
 cmp ax,12
 jb .t
 mov bx,bw12
.t:
 mov [V_WTAB],bx
 mov dx,ax
 mov cx,FONT_BERK
 xor ah,ah
 KCALL 366                        ; GrSetFont
 pop di
 push di
 xor al,al
 mov ah,0xff
 KCALL 362                        ; GrSetTextStyle
 pop di
 ret

info_center:
 push bx
 xor dx,dx
 push si
.w:
 mov al,[cs:si]
 or al,al
 jz .e
 inc si
 sub al,0x20
 jb .w
 xor ah,ah
 mov bx,ax
 add bx,[V_WTAB]
 mov al,[cs:bx]
 add dx,ax
 jmp .w
.e:
 pop si
 pop bx
 mov ax,[V_FW]
 sub ax,dx
 sar ax,1
 jns .x
 xor ax,ax
.x:
 push di
 push si
 push ds
 push cs
 pop ds
 xor cx,cx
 KCALL 330                        ; GrDrawText
 pop ds
 pop si
 pop di
 ret

; size, y, text (GEOS charset: 0x9A o-umlaut, 0x9F u-umlaut, 0xA9 copyright,
; 0x8A a-umlaut, 0xA7 sz)
info_tab:
 db 12
 dw 6
 db 'Sarkwo',0
 db 12
 dw 24
 db 'Version 1.2',0
 db 1
 dw 46
%ifdef LANG_EN
 db 10
 dw 126
 db 'Puzzle game: push all balls',0
 db 10
 dw 140
 db 'onto the dots of their colours',0
 db 10
 dw 154
 db 'After SARKWO for the iPad, own code',0
 db 10
 dw 168
 db 'in 8086 assembler for GeoWorks 1.*',0
%else
 db 10
 dw 126
 db 'Denkspiel: alle Kugeln auf die',0
 db 10
 dw 140
 db 'Punkte ihrer Farbe schieben',0
 db 10
 dw 154
 db 'Nach SARKWO f',0x9F,'rs iPad, eigener Code',0
 db 10
 dw 168
 db 'in 8086-Assembler f',0x9F,'r GeoWorks 1.*',0
%endif
 db 12
 dw 190
 db '2026 ',0xA9,' by M',0x9A,'llerjaner',0
 db 12
 dw 208
 db 'Johannes M',0x9A,'ller, Syhra',0
%ifdef LANG_EN
 db 10
 dw 228
 db 'Apache License 2.0',0
%else
 db 10
 dw 228
 db 'Apache-Lizenz 2.0',0
%endif
 db 10
 dw 242
 db 'Build: 20261215-SRKW3',0
 db 0

; ---------------------------------------------------------------- menus
; Level-Menues: Erstes/voriges/naechstes/hoechstes Level setzen level und
; fallen in m_level_set durch, das den Fortschritt speichert (damit das Spiel
; beim naechsten Start hier weitergeht) und das Level neu aufbaut. Neustart
; speichert nicht, weil sich das Level nicht geaendert hat. can_next meldet
; per CF, ob das naechste Level schon freigeschaltet ist (level < maxlevel).
m_first:
 VIS_ENTER
 mov word [cs:level],1
 jmp m_level_set
m_prev:
 VIS_ENTER
 cmp word [cs:level],1
 jbe m_done
 dec word [cs:level]
 jmp m_level_set
m_next:
 VIS_ENTER
 call can_next
 jc m_done
 inc word [cs:level]
 jmp m_level_set
m_max:
 VIS_ENTER
 mov ax,[cs:maxlevel]
 mov [cs:level],ax
m_level_set:
 call save_progress
m_restart_body:
 call start_level
 call redraw
m_done:
 jmp vis_ret
m_restart:
 VIS_ENTER
 jmp m_restart_body
m_undo:
 VIS_ENTER
 call undo
 jmp vis_ret

; CF = 0 when the next level is unlocked
can_next:
 mov ax,[cs:level]
 cmp ax,[cs:maxlevel]
 jae .no
 clc
 ret
.no:
 stc
 ret

; ---------------------------------------------------------------- vis
; Zeichnen: V_WIN=1 erlaubt redraw/panel_now das Malen. Beim ersten Mal wird
; Fortschritt geladen und das Level aufgebaut; DI (GState) liegt solange auf
; dem Stapel. vis_exposed gibt die Nachricht an die Oberklasse weiter, die
; MSG_VIS_DRAW ausloest.
vis_draw:
 VIS_ENTER
 mov word [V_WIN],1
 mov di,bp
 cmp byte [cs:inited],0
 jne .paint
 push di
 call load_progress
 call start_level
 pop di
.paint:
 call paint
 jmp vis_ret

vis_exposed:
 VIS_ENTER
 mov word [V_WIN],1
 mov ax,0x0049
 jmp vis_super

vis_ret:
 mov si,[V_OSI]
 mov ds,[V_ODS]
 retf

vis_super:
 push ds
 pop es
 mov si,[V_OSI]
 mov ds,[V_ODS]
 mov di,VIS_CLASS
 KCALL 489
 retf

; Tasten: Loslassen/Statustasten ignorieren. Pfeile schieben alle Kugeln in
; diese Richtung (Nummern 0 rechts, 1 oben, 2 links, 3 unten),
; Eingabe/Leertaste geht nach einem Gewinn ins naechste Level, Ruecktaste/U
; nimmt den Zug zurueck, R startet das Level neu, N/P wechseln das Level (N
; nur wenn freigeschaltet). Behandelte Tasten melden 8000h, der Rest geht an
; die Oberklasse.
vis_kbd_char:
 VIS_ENTER
 test dl,0x81                    ; ignore key releases (see Snake)
 jnz .pass
 cmp ch,0xff
 jne .ascii
 cmp cl,0x90                     ; VC_UP
 je .up
 cmp cl,0x91                     ; VC_DOWN
 je .down
 cmp cl,0x92                     ; VC_RIGHT
 je .right
 cmp cl,0x93                     ; VC_LEFT
 je .left
 cmp cl,0x8d                     ; VC_ENTER
 je .fire
 cmp cl,0x88                     ; VC_BACKSPACE
 je .undo
 jmp .pass
.ascii:
 mov al,cl
 cmp al,' '
 je .fire
 cmp al,13
 je .fire
 or al,0x20
 cmp al,'r'
 je .restart
 cmp al,'n'
 je .next
 cmp al,'p'
 je .prev
 cmp al,'u'
 je .undo
 jmp .pass
.up:
 mov al,1
 jmp .dir
.down:
 mov al,3
 jmp .dir
.right:
 mov al,0
 jmp .dir
.left:
 mov al,2
.dir:
 call push_dir
 jmp .eaten
.fire:
 cmp byte [cs:won],0
 je .eaten
 call click_won
 jmp .eaten
.undo:
 call undo
 jmp .eaten
.restart:
 call start_level
 jmp .redraw
.next:
 call can_next
 jc .eaten
 inc word [cs:level]
 jmp .newlevel
.prev:
 cmp word [cs:level],1
 jbe .eaten
 dec word [cs:level]
.newlevel:
 call save_progress
 call start_level
.redraw:
 call redraw
.eaten:
 mov ax,0x8000
 jmp vis_ret
.pass:
 mov ax,0x007b
 jmp vis_super

; Left button. On the arrow pad in the panel: push that way. On the board:
; push towards the side of the click, seen from the middle of the track
; (the larger of the horizontal and vertical distance decides).
; Maus: Nach einem Gewinn fuehrt jeder Klick weiter. Sonst entscheidet die
; X-Position: Rechts von PX liegt das Pfeilfeld der Seitenleiste, die Zelle
; (3x3) wird per padmap in eine Richtung uebersetzt, Ecken und Mitte (0FFh)
; tun nichts. Auf dem Feld entscheidet die groessere der beiden Abweichungen
; von der Feldmitte, ob waagerecht oder senkrecht geschoben wird, das
; Vorzeichen gibt die Richtung.
vis_start_select:
 VIS_ENTER
 cmp byte [cs:won],0
 je .play
 call click_won
 jmp .done
.play:
 cmp cx,PX
 jl .board
 ; arrow pad: cells PADX + col*PADC, PADY + row*PADC
 sub cx,PADX
 jl .done
 sub dx,PADY
 jl .done
 mov ax,cx
 mov bl,PADC
 div bl
 or ah,ah                        ; (remainder is ignored)
 mov cl,al                       ; column 0..2
 mov ax,dx
 div bl
 mov ch,al                       ; row 0..2
 cmp cl,2
 ja .done
 cmp ch,2
 ja .done
 mov al,ch
 mov bl,3
 mul bl
 add al,cl
 xor ah,ah
 mov bx,ax
 mov al,[cs:padmap+bx]
 cmp al,0xff
 je .done
 call push_dir
 jmp .done
.board:
 mov ax,[cs:boardw]
 shr ax,1
 add ax,[cs:bx0]
 sub cx,ax                       ; CX = dx from the middle
 mov ax,[cs:boardh]
 shr ax,1
 add ax,[cs:by0]
 sub dx,ax                       ; DX = dy
 mov ax,cx
 or ax,ax
 jns .ax
 neg ax
.ax:
 mov bx,dx
 or bx,bx
 jns .ay
 neg bx
.ay:
 cmp ax,bx
 jb .vertical
 mov al,0                        ; right
 or cx,cx
 jns .go
 mov al,2                        ; left
 jmp .go
.vertical:
 mov al,3                        ; down
 or dx,dx
 jns .go
 mov al,1                        ; up
.go:
 call push_dir
.done:
 mov ax,0x8000
 jmp vis_ret

; After a solved level: the next level (or the same one again at the end).
click_won:
 call can_next
 jc .again
 inc word [cs:level]
 call save_progress
.again:
 call start_level
 call redraw
 ret

; ---------------------------------------------------------------- pushing
; AL = direction (0 right, 1 up, 2 left, 3 down). All balls move at the same
; time, one point per tick, each as far as it can. The rules are the same as
; in tools/rules.py (reference for the level generator and the tests):
;  - a ball rolls straight on in the pushed direction only, never round a
;    corner; it stops where the line does not go on that way;
;  - it stops before a stopped ball (the balls in front hold back the ones
;    behind them); it may follow a ball that still rolls. A ball held back
;    at a corner or crossing can go another way with the next push;
;  - (also a ball coming towards it and two balls wanting the same point,
;    the lower number first - kept from the general rules, cannot happen
;    when all roll the same way.) These checks repeat until nothing changes.
; Der Schub in vier Schritten je Takt: 1) Jede Kugel, die in Schub- richtung
; eine Bahn hat, waehlt ihren naechsten Punkt (want/wdir); seen[] je Kugel
; verhindert, dass eine Kugel einen Punkt zweimal besucht und im Kreis laeuft.
; 2) Blockaden aufloesen, bis sich nichts mehr aendert: Wer auf eine stehende
; Kugel, eine entgegen- kommende oder denselben Punkt wie eine niedrigere
; Kugel will, bleibt stehen; das kann weitere Kugeln hinter ihm stoppen,
; deshalb die Wiederholung. 3) Erst alle alten Punkte freigeben (occ
; loeschen), dann alle neuen besetzen, damit Nachruecken in einen gerade frei
; gewordenen Punkt geht. 4) Nur alte und neue Punkte der bewegten Kugeln neu
; malen und kurz schlafen (2 Ticks, Erfahrungswert), dann der naechste Takt.
; upos sichert vor dem ersten Takt die Ausgangspositionen fuer undo.
push_dir:
 cmp byte [cs:won],0
 jne .ret0
 mov [cs:pd],al
 mov byte [cs:pmoved],0
 xor si,si                       ; SI = ball
.init:
 mov al,[cs:pd]
 mov [cs:head+si],al
 mov bl,[cs:bpos+si]
 mov [cs:upos+si],bl             ; positions before the push (undo)
 xor bh,bh
 mov di,si
 shl di,1
 mov di,[cs:seenoff+di]          ; DI = this ball's row of seen points
 push bx
 mov cx,MAXN
 xor bx,bx
.clrseen:
 mov byte [cs:seen+di+bx],0
 inc bx
 loop .clrseen
 pop bx
 mov byte [cs:seen+di+bx],1
 mov al,[cs:pd]
 xor ah,ah
 push si
 mov si,ax
 mov al,[cs:dbit+si]
 pop si
 mov ah,0
 test [cs:links+bx],al
 jz .stand
 inc ah
.stand:
 mov [cs:moving+si],ah
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .init

.tick:
 ; every moving ball chooses its next point
 xor si,si
.choose:
 cmp byte [cs:moving+si],0
 je .cnext
 mov bl,[cs:bpos+si]
 xor bh,bh
 mov dl,[cs:links+bx]            ; DL = lines here
 mov dh,[cs:head+si]
 xor dh,2                        ; DH = back
 mov al,[cs:pd]
 call may_go                     ; straight on in the pushed direction only
 jnc .chosen
.stop:
 mov byte [cs:moving+si],0
 jmp .cnext
.chosen:
 mov [cs:wdir+si],al
 call step_index                 ; BX = next point
 mov di,si
 shl di,1
 mov di,[cs:seenoff+di]
 cmp byte [cs:seen+di+bx],0
 jne .stop
 mov [cs:want+si],bl
.cnext:
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .choose

 ; stop balls that are blocked, until nothing changes
.resolve:
 mov byte [cs:pchanged],0
 xor si,si
.ri:
 cmp byte [cs:moving+si],0
 je .rnext
 mov al,[cs:want+si]             ; AL = wanted point
 mov ah,[cs:bpos+si]             ; AH = own point
 xor di,di
.rj:
 cmp di,si
 je .rjn
 cmp [cs:bpos+di],al
 jne .rk
 cmp byte [cs:moving+di],0
 je .blocked                     ; a stopped ball is there
 cmp [cs:want+di],ah
 je .blocked                     ; it comes towards us
.rk:
 cmp di,si
 jae .rjn
 cmp byte [cs:moving+di],0
 je .rjn
 cmp [cs:want+di],al
 je .blocked                     ; a lower number wants the same point
.rjn:
 inc di
 mov bx,di
 cmp bl,[cs:nballs]
 jb .rj
 jmp .rnext
.blocked:
 mov byte [cs:moving+si],0
 mov byte [cs:pchanged],1
.rnext:
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .ri
 cmp byte [cs:pchanged],0
 jne .resolve

 ; move them: first free all old points, then take the new ones
 mov byte [cs:pany],0
 xor si,si
.free:
 cmp byte [cs:moving+si],0
 je .fnext
 mov byte [cs:pany],1
 mov bl,[cs:bpos+si]
 xor bh,bh
 mov [cs:oldp+si],bl
 mov byte [cs:occ+bx],0
.fnext:
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .free
 cmp byte [cs:pany],0
 je .finished
 mov byte [cs:pmoved],1
 xor si,si
.take:
 cmp byte [cs:moving+si],0
 je .tnext
 mov bl,[cs:want+si]
 xor bh,bh
 mov [cs:bpos+si],bl
 mov ax,si
 inc al
 mov [cs:occ+bx],al
 mov al,[cs:wdir+si]
 mov [cs:head+si],al
 mov di,si
 shl di,1
 mov di,[cs:seenoff+di]
 mov byte [cs:seen+di+bx],1
.tnext:
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .take
 ; one frame: the old and the new points of the moving balls
 call gs_begin
 jc .slept
 xor si,si
.frame:
 cmp byte [cs:moving+si],0
 je .frnext
 push si
 mov bl,[cs:oldp+si]
 xor bh,bh
 call draw_point
 pop si
 push si
 mov bl,[cs:bpos+si]
 xor bh,bh
 call draw_point
 pop si
.frnext:
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .frame
 call gs_end
 mov ax,2
 call sleep_ax
.slept:
 jmp .tick

; Schub vorbei: Hat sich nichts bewegt, war es kein Zug und es wird nichts
; gezaehlt. Sonst kommen die Ausgangspositionen als ein Eintrag (MAXB Byte)
; auf den Undo-Stapel; ist er voll (UMAX Eintraege), faellt der aelteste
; Eintrag durch Verschieben heraus. Die Zugzahl steigt, gedeckelt bei 999 fuer
; die Anzeige.
.finished:
 cmp byte [cs:pmoved],0
 je .ret0
 ; one move: remember the positions before it (undo) and count it
 mov bx,[cs:usp]
 cmp bx,UMAX*MAXB
 jb .room
 ; full: drop the oldest entry
 xor bx,bx
.shift:
 mov al,[cs:ustack+bx+MAXB]
 mov [cs:ustack+bx],al
 inc bx
 cmp bx,(UMAX-1)*MAXB
 jb .shift
.room:
 xor si,si
.store:
 mov al,[cs:upos+si]
 mov [cs:ustack+bx],al
 inc bx
 inc si
 cmp si,MAXB
 jb .store
 mov [cs:usp],bx
 cmp word [cs:moves],999
 jae .counted
 inc word [cs:moves]
.counted:
 jmp after_move
.ret0:
 ret

; AL = direction, DL = lines at the point, DH = back direction:
; CF = 0 when the ball may go that way. Keeps all registers.
may_go:
 cmp al,dh
 je .no
 push bx
 mov bl,al
 xor bh,bh
 mov bl,[cs:dbit+bx]
 test dl,bl
 pop bx
 jz .no
 clc
 ret
.no:
 stc
 ret

; After a push: solved? Then remember the result and unlock.
; Nach jedem zaehlenden Schub: Steht jede Kugel auf ihrem Ziel (bpos gegen
; tpos), ist das Level geschafft. Die Zugzahl wird auf 255 gedeckelt in best[]
; uebernommen, wenn sie besser ist (0 heisst noch nie geschafft), das naechste
; Level freigeschaltet (hoechstens NLEVELS) und alles gespeichert. Sonst wird
; nur die Seitenleiste neu gemalt, das Feld stimmt schon.
after_move:
 xor bx,bx
.l:
 mov al,[cs:bpos+bx]
 cmp al,[cs:tpos+bx]
 jne .panel
 inc bx
 cmp bl,[cs:nballs]
 jb .l
 mov byte [cs:won],1
 mov bx,[cs:level]
 dec bx
 mov ax,[cs:moves]
 cmp ax,255
 jbe .m
 mov ax,255
.m:
 mov ah,[cs:best+bx]
 or ah,ah
 jz .better
 cmp al,ah
 jae .unlock
.better:
 mov [cs:best+bx],al
.unlock:
 mov ax,[cs:level]
 inc ax
 cmp ax,NLEVELS
 jbe .ml
 mov ax,NLEVELS
.ml:
 cmp ax,[cs:maxlevel]
 jbe .save
 mov [cs:maxlevel],ax
.save:
 call save_progress
 jmp redraw                      ; the panel shows the result
.panel:
 jmp panel_now

; U, Backspace, menu: the positions before the last push come back.
; Zug zurueck: Obersten Eintrag vom Undo-Stapel holen, erst alle Kugeln aus
; occ austragen, dann die alten Positionen eintragen; in zwei Durchlaeufen,
; damit keine Kugel die andere ueberschreibt. Zugzahl sinkt, ein etwaiger
; Gewinn wird zurueckgenommen, dann alles neu zeichnen. Leerer Stapel tut
; nichts.
undo:
 mov bx,[cs:usp]
 or bx,bx
 jz .ret
 sub bx,MAXB
 mov [cs:usp],bx
 xor si,si
.clr:
 mov dl,[cs:bpos+si]
 push bx
 mov bl,dl
 xor bh,bh
 mov byte [cs:occ+bx],0
 pop bx
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .clr
 xor si,si
.set:
 mov dl,[cs:ustack+bx+si]
 mov [cs:bpos+si],dl
 push bx
 mov bl,dl
 xor bh,bh
 mov ax,si
 inc al
 mov [cs:occ+bx],al
 pop bx
 inc si
 mov ax,si
 cmp al,[cs:nballs]
 jb .set
 cmp word [cs:moves],0
 je .w
 dec word [cs:moves]
.w:
 mov byte [cs:won],0
 call redraw
.ret:
 ret

; Neu zeichnen ausserhalb von MSG_VIS_DRAW wie in Net: GState auf die Sicht
; holen, MSG_VIS_DRAW ans eigene Objekt schicken (GEOS setzt die
; Clipping-Region), GState zerstoeren. V_ODS/V_OSI werden gerettet, weil der
; verschachtelte Aufruf VIS_ENTER erneut macht. gs_begin/gs_end sind die
; schlanke Variante fuer Animationsbilder und die Seitenleiste: GState holen,
; malen, zerstoeren, und die gesicherten Objektregister wiederherstellen.
redraw:
 cmp word [V_WIN],0
 je .done
 push word [V_ODS]
 push word [V_OSI]
 call begin_direct
 jc .restore
 ; Draw through MSG_VIS_DRAW, like Net and GeoArrows, so GEOS clips.
 push di
 push bp
 mov bp,di
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2071
 xor cx,cx
 mov di,0x8080
 KCALL 169
 pop bp
 pop di
 KCALL 212
.restore:
 pop word [V_OSI]
 pop word [V_ODS]
.done:
 ret

begin_direct:
 push si
 push bp
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2063                   ; MSG_VIS_VUP_CREATE_GSTATE
 mov di,0x8080
 KCALL 169
 mov di,bp
 pop bp
 pop si
 or di,di
 jz .no
 clc
 ret
.no:
 stc
 ret

; GState for drawing outside MSG_VIS_DRAW (animation frames). DI = GState,
; CF = 1 when there is no window. gs_end releases it.
gs_begin:
 cmp word [V_WIN],0
 je .no
 mov ax,[V_ODS]
 mov [cs:sv_ods],ax
 mov ax,[V_OSI]
 mov [cs:sv_osi],ax
 call begin_direct
 jc .back
 mov [cs:gstate],di
 ret
.back:
 call gs_restore
.no:
 stc
 ret

gs_end:
 mov di,[cs:gstate]
 KCALL 212                       ; GrDestroyState
gs_restore:
 mov ax,[cs:sv_ods]
 mov [V_ODS],ax
 mov ax,[cs:sv_osi]
 mov [V_OSI],ax
 ret

sleep_ax:
 KCALL 184                       ; TimerSleep
 ret

; AL = row, AH = column -> BX = point index. Destroys AX.
idx_of:
 mov bl,ah
 xor bh,bh
 mul byte [cs:cols]
 add bx,ax
 ret

; ---------------------------------------------------------------- levels
; Reads level [level] from levels.inc: track links, balls, targets, par;
; then the size of the points and the colour theme.
; Level aufbauen: links/occ/tgt leeren, ueber level_tab den Datensatz holen
; (Spalten, Zeilen, Zahl der Bahnabschnitte). Jeder Abschnitt wird mit
; lay_segment in links-Bits verwandelt. Danach Kugeln (Spalte, Zeile, Farbe)
; und Ziele (Spalte, Zeile) eintragen; occ/tgt bekommen Kugelnummer+1, damit 0
; frei heisst. par ist die kleinste Zugzahl aus dem Generator. Geometrie:
; pitch ist der Punktabstand, der in BAW x BAH passt, hoechstens MAXPITCH; das
; Feld wird darin zentriert. Radien und Liniendicke sind Bruchteile von pitch
; (Gestaltungswerte, Mindestgroesse 2), damit kleine Level gross und grosse
; Level lesbar bleiben. Das Farbthema wechselt mit level mod 4 durch die
; themes-Tabelle.
start_level:
 mov cx,MAXN
 xor bx,bx
.clr:
 mov byte [cs:links+bx],0
 mov byte [cs:occ+bx],0
 mov byte [cs:tgt+bx],0
 inc bx
 loop .clr
 mov bx,[cs:level]
 dec bx
 shl bx,1
 mov si,[cs:level_tab+bx]
 mov al,[cs:si]
 mov [cs:cols],al
 mov al,[cs:si+1]
 mov [cs:rows],al
 mov cl,[cs:si+2]
 add si,3
.seg:
 or cl,cl
 jz .segs_done
 push cx
 call lay_segment
 pop cx
 add si,4
 dec cl
 jmp .seg
.segs_done:
 mov cl,[cs:si]
 mov [cs:nballs],cl
 inc si
 xor dx,dx                       ; DL = ball
.ball:
 mov al,[cs:si+1]
 mov ah,[cs:si]
 call idx_of
 mov di,dx
 mov [cs:bpos+di],bl
 mov al,[cs:si+2]
 mov [cs:bcol+di],al
 inc dl
 mov [cs:occ+bx],dl
 add si,3
 cmp dl,[cs:nballs]
 jb .ball
 xor dx,dx
.target:
 mov al,[cs:si+1]
 mov ah,[cs:si]
 call idx_of
 mov di,dx
 mov [cs:tpos+di],bl
 inc dl
 mov [cs:tgt+bx],dl
 add si,2
 cmp dl,[cs:nballs]
 jb .target
 mov al,[cs:si]
 mov [cs:par],al
 mov word [cs:moves],0
 mov word [cs:usp],0
 mov byte [cs:won],0
 mov byte [cs:inited],1
 ; geometry: the distance of two points, at most MAXPITCH
 mov ax,BAW
 xor dx,dx
 mov cl,[cs:cols]
 xor ch,ch
 div cx
 mov si,ax
 mov ax,BAH
 xor dx,dx
 mov cl,[cs:rows]
 div cx
 mov cx,si
 cmp ax,cx
 jbe .p1
 mov ax,cx
.p1:
 cmp ax,MAXPITCH
 jbe .p2
 mov ax,MAXPITCH
.p2:
 mov [cs:pitch],ax
 mov cl,[cs:cols]
 xor ch,ch
 mul cx
 mov [cs:boardw],ax
 mov bx,BAW
 sub bx,ax
 shr bx,1
 add bx,OX
 mov [cs:bx0],bx
 mov ax,[cs:pitch]
 mov cl,[cs:rows]
 mul cx
 mov [cs:boardh],ax
 mov bx,BAH
 sub bx,ax
 shr bx,1
 add bx,OY
 mov [cs:by0],bx
 mov ax,[cs:pitch]
 mov cl,7                        ; ball radius 7/16 of the distance
 mul cl
 mov cl,4
 shr ax,cl
 mov [cs:rball],ax
 mov cl,3
 mul cl
 shr ax,cl                       ; hole: 3/8 of the ball
 mov [cs:rhole],ax
 mov ax,[cs:pitch]
 shr ax,1
 shr ax,1                        ; dots: a quarter
 cmp ax,2
 jae .d
 mov ax,2
.d:
 mov [cs:rdot],ax
 mov ax,[cs:pitch]
 mov cl,3
 mul cl
 mov cl,4
 shr ax,cl                       ; junction dots: 3/16
 cmp ax,2
 jae .n
 mov ax,2
.n:
 mov [cs:rnode],ax
 mov ax,[cs:pitch]
 mov cl,11
 div cl
 xor ah,ah
 cmp ax,2
 jae .t
 mov ax,2
.t:
 mov [cs:thick],ax
 ; colour theme changes with the level, as in the iPad game
 mov ax,[cs:level]
 dec ax
 and ax,3
 mov bx,ax
 shl bx,1
 shl bx,1
 add bx,themes
 mov al,[cs:bx]
 mov [cs:c_bg],al
 mov al,[cs:bx+1]
 mov [cs:c_track],al
 mov al,[cs:bx+2]
 mov [cs:c_text],al
 ret

; [cs:si] = x1, y1, x2, y2: links the points along the segment.
; Einen geraden Bahnabschnitt eintragen: Aus Anfangs- und Endpunkt Richtung
; und Laenge bestimmen (nur waagerecht oder senkrecht), dann Schritt fuer
; Schritt dem Punkt das Bit in Laufrichtung und dem Nachbarpunkt das Gegenbit
; geben, damit die Bahn von beiden Seiten befahrbar ist und Ecken/Kreuzungen
; von selbst entstehen, wo Abschnitte sich treffen.
lay_segment:
 mov al,[cs:si+1]
 mov ah,[cs:si]
 call idx_of                     ; BX = first point
 mov al,[cs:si+2]
 sub al,[cs:si]                  ; dx
 mov ah,[cs:si+3]
 sub ah,[cs:si+1]                ; dy
 mov dl,0                        ; direction right
 mov cl,al
 or al,al
 jg .len
 mov dl,2                        ; left
 neg cl
 or al,al
 jl .len
 mov dl,3                        ; down
 mov cl,ah
 or ah,ah
 jg .len
 mov dl,1                        ; up
 neg cl
.len:
 or cl,cl
 jz .ret
 mov [cs:sdir],dl
 mov [cs:slen],cl
.l:
 mov al,[cs:sdir]
 xor ah,ah
 mov di,ax
 mov al,[cs:dbit+di]
 or [cs:links+bx],al
 mov al,[cs:sdir]
 call step_index                 ; BX = next point
 mov al,[cs:sdir]
 xor al,2                        ; opposite direction
 xor ah,ah
 mov di,ax
 mov al,[cs:dbit+di]
 or [cs:links+bx],al
 dec byte [cs:slen]
 jnz .l
.ret:
 ret

; BX = point, AL = direction -> BX = next point in that direction.
step_index:
 push si
 mov ah,0
 mov si,ax
 mov al,[cs:ddel+si]
 cbw
 test si,1
 jz .add
 push cx
 mov cl,[cs:cols]
 imul cl
 pop cx
.add:
 add bx,ax
 pop si
 ret

; ---------------------------------------------------------------- drawing
draw_text:
 push ds
 push cs
 pop ds
 push di
 KCALL 330                       ; GrDrawText
 pop di
 pop ds
 ret

set_area:
 push di
 xor ah,ah
 KCALL 355                       ; GrSetAreaColor
 pop di
 ret

set_text_color:
 push di
 xor ah,ah
 KCALL 359                       ; GrSetTextColor
 pop di
 ret

set_font:
 push di
 KCALL 366                       ; GrSetFont
 pop di
 ret

fill_rect:
 push di
 KCALL 336                       ; GrFillRect
 pop di
 ret

ui_font:
 mov cx,FONT_UI
 mov dx,10
 mov ax,10
 jmp set_font

big_font:
 mov cx,FONT_TITLE
 mov dx,18
 mov ax,18
 jmp set_font

; Filled disc at (ccx, ccy), AX = radius, BL = colour. Drawn in rows.
; Gefuellte Scheibe ohne Ellipsen-Fuellung des Kerns: Zeile fuer Zeile von -r
; bis +r; aus dem Kreisgesetz wird die halbe Zeilen- breite gesucht, indem CX
; von r abwaerts geht, bis CX*CX in den Rest r*r+r-dy*dy passt. Das +r macht
; kleine Scheiben runder (Erfahrungswert). Jede Zeile ist ein ein Pixel hohes
; Rechteck. Nur Multiplikationen, keine Wurzel, wie es der 8086-Code braucht.
disc:
 mov [cs:crad],ax
 mov al,bl
 call set_area
 mov ax,[cs:crad]
 mov cx,ax
 mul cx
 add ax,[cs:crad]
 mov [cs:crr],ax                 ; r*r + r: rounder small discs
 mov ax,[cs:crad]
 neg ax
 mov [cs:cdy],ax
.row:
 mov ax,[cs:cdy]
 imul ax
 mov bx,[cs:crr]
 sub bx,ax                       ; BX = r*r + r - dy*dy
 mov cx,[cs:crad]
.w:
 mov ax,cx
 mul cx
 cmp ax,bx
 jbe .have
 dec cx
 jmp .w
.have:
 mov ax,[cs:ccx]
 sub ax,cx
 mov bx,[cs:ccy]
 add bx,[cs:cdy]
 add cx,[cs:ccx]
 inc cx
 mov dx,bx
 inc dx
 call fill_rect
 inc word [cs:cdy]
 mov ax,[cs:cdy]
 cmp ax,[cs:crad]
 jle .row
 ret

; BX = point index: its square as it is now (background, line pieces,
; junction dot, target dot, ball, selection frame). DI = GState.
; Einen Punkt komplett malen: Aus dem Index Spalte/Zeile, daraus Zellursprung
; gx/gy, Mitte ccx/ccy und Linienrand lx/ly ableiten. Hintergrund, dann je
; gesetztem links-Bit ein Linienstueck von der Mitte zur Kante; an Enden,
; Ecken und Kreuzungen ein Knotenpunkt, nicht auf gerader Bahn (5 =
; rechts+links, 10 = oben+unten). Zielpunkt als dunkle Scheibe mit heller
; Mitte, Kugel als graue Scheibe mit farbiger Mitte und Loch; das Loch ist
; weiss, wenn die Kugel auf ihrem eigenen Ziel steht. Diese eine Routine malt
; sowohl das ganze Feld als auch die Animationsbilder in push_dir.
draw_point:
 mov [cs:dp],bl
 mov ax,bx
 div byte [cs:cols]              ; AL = row, AH = column
 push ax
 mov al,ah
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:bx0]
 mov [cs:gx],ax
 pop ax
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:by0]
 mov [cs:gy],ax
 mov ax,[cs:pitch]
 shr ax,1
 mov bx,ax
 add ax,[cs:gx]
 mov [cs:ccx],ax
 add bx,[cs:gy]
 mov [cs:ccy],bx
 mov ax,[cs:thick]
 shr ax,1
 mov bx,[cs:ccx]
 sub bx,ax
 mov [cs:lx],bx                  ; left / top edge of a line
 mov bx,[cs:ccy]
 sub bx,ax
 mov [cs:ly],bx
 ; background
 mov al,[cs:c_bg]
 call set_area
 mov ax,[cs:gx]
 mov bx,[cs:gy]
 mov cx,ax
 add cx,[cs:pitch]
 mov dx,bx
 add dx,[cs:pitch]
 call fill_rect
 mov bl,[cs:dp]
 xor bh,bh
 mov al,[cs:links+bx]
 mov [cs:dl_],al
 or al,al
 jz .target
 ; line pieces from the middle to the edges
 mov al,[cs:c_track]
 call set_area
 test byte [cs:dl_],1            ; right
 jz .nr
 mov ax,[cs:lx]
 mov bx,[cs:ly]
 mov cx,[cs:gx]
 add cx,[cs:pitch]
 mov dx,bx
 add dx,[cs:thick]
 call fill_rect
.nr:
 test byte [cs:dl_],4            ; left
 jz .nl
 mov ax,[cs:gx]
 mov bx,[cs:ly]
 mov cx,[cs:lx]
 add cx,[cs:thick]
 mov dx,bx
 add dx,[cs:thick]
 call fill_rect
.nl:
 test byte [cs:dl_],2            ; up
 jz .nu
 mov ax,[cs:lx]
 mov bx,[cs:gy]
 mov cx,ax
 add cx,[cs:thick]
 mov dx,[cs:ly]
 add dx,[cs:thick]
 call fill_rect
.nu:
 test byte [cs:dl_],8            ; down
 jz .nd
 mov ax,[cs:lx]
 mov bx,[cs:ly]
 mov cx,ax
 add cx,[cs:thick]
 mov dx,[cs:gy]
 add dx,[cs:pitch]
 call fill_rect
.nd:
 ; a dot at ends, corners and junctions (not on a straight line)
 mov al,[cs:dl_]
 cmp al,5
 je .target
 cmp al,10
 je .target
 mov ax,[cs:rnode]
 mov bl,[cs:c_track]
 call disc
.target:
 mov bl,[cs:dp]
 xor bh,bh
 mov al,[cs:tgt+bx]
 or al,al
 jz .ball
 dec al
 call ball_colours
 mov ax,[cs:rdot]
 inc ax
 mov bl,[cs:k_dark]
 call disc
 mov ax,[cs:rdot]
 mov bl,[cs:k_light]
 call disc
.ball:
 mov bl,[cs:dp]
 xor bh,bh
 mov al,[cs:occ+bx]
 or al,al
 jz .ret
 dec al
 mov [cs:db_],al
 call ball_colours
 mov ax,[cs:rball]
 mov bl,C_DGREY
 call disc
 mov ax,[cs:rball]
 dec ax
 mov bl,[cs:k_light]
 call disc
 ; the hole is white when the ball sits on its own target
 mov bl,[cs:db_]
 xor bh,bh
 mov al,[cs:tpos+bx]
 mov bl,[cs:k_dark]
 cmp al,[cs:dp]
 jne .hole
 mov bl,C_WHITE
.hole:
 mov ax,[cs:rhole]
 call disc
.ret:
 ret

; AL = ball -> k_light, k_dark (its colours)
ball_colours:
 mov bl,al
 xor bh,bh
 mov bl,[cs:bcol+bx]
 mov al,[cs:col_light+bx]
 mov [cs:k_light],al
 mov al,[cs:col_dark+bx]
 mov [cs:k_dark],al
 ret

paint:
 mov al,[cs:c_bg]
 call set_area
 FILL 0,0,VIEW_W,VIEW_H
 mov al,[cs:c_text]
 call set_text_color
 call big_font
 mov ax,OX
 mov bx,10
 mov si,title
 mov cx,title_end-title
 call draw_text
 xor bx,bx
.pt:
 cmp byte [cs:links+bx],0
 je .next
 push bx
 call draw_point
 pop bx
.next:
 inc bx
 cmp bx,MAXN
 jb .pt
 jmp paint_panel

; Repaint just the side panel (after a ball has moved).
panel_now:
 call gs_begin
 jc .out
 mov al,[cs:c_bg]
 call set_area
 FILL PX,OY-4,VIEW_W,VIEW_H
 call paint_panel
 call gs_end
.out:
 ret

; ---- text buffer helpers
buf_reset:
 mov word [cs:blen],0
 ret

buf_str:
 jcxz .done
 mov al,[cs:si]
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 inc si
 dec cx
 jmp buf_str
.done:
 ret

buf_num:
 xor cx,cx
 mov bx,10
.div:
 xor dx,dx
 div bx
 push dx
 inc cx
 or ax,ax
 jnz .div
.out:
 pop ax
 add al,'0'
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 loop .out
 ret

buf_draw:
 mov si,buf
 mov cx,[cs:blen]
 jmp draw_text

; BX = y, SI/CX = label, AX = number; num_line shows 0 as a dash
num_line0:
 mov byte [cs:nodash],1
 jmp num_go
num_line:
 mov byte [cs:nodash],0
num_go:
 push ax
 push bx
 call buf_reset
 call buf_str
 pop bx
 pop ax
 push bx
 cmp byte [cs:nodash],0
 jne .num
 or ax,ax
 jz .dash
.num:
 call buf_num
 jmp .draw
.dash:
 mov bx,[cs:blen]
 mov byte [cs:buf+bx],'-'
 inc word [cs:blen]
.draw:
 pop bx
 mov ax,PX
 jmp buf_draw

; Seitenleiste: Level x von 80, die Kugeln des Levels als Farb- legende,
; Zuege, Optimalzahl und eigener Rekord als Zahlenzeilen. Nach dem Gewinn
; steht dort statt der Hilfe der Glueckwunsch, gegebenenfalls der
; Optimal-Hinweis und wie es weitergeht; sonst die Hilfezeilen (LINE-Liste).
; Zum Schluss immer das Pfeilfeld.
paint_panel:
 mov al,[cs:c_text]
 call set_text_color
 call big_font
 call buf_reset
 mov si,s_level
 mov cx,s_level_end-s_level
 call buf_str
 mov ax,[cs:level]
 call buf_num
 mov si,s_of
 mov cx,s_of_end-s_of
 call buf_str
 mov ax,NLEVELS
 call buf_num
 mov ax,PX
 mov bx,OY-4
 call buf_draw
 ; the balls of this level, in their colours
 mov byte [cs:db_],0
.legend:
 mov al,[cs:db_]
 call ball_colours
 mov al,[cs:db_]
 mov ah,0
 mov cl,22
 mul cl
 add ax,PX+9
 mov [cs:ccx],ax
 mov word [cs:ccy],OY+33
 mov ax,8
 mov bl,C_DGREY
 call disc
 mov ax,7
 mov bl,[cs:k_light]
 call disc
 mov ax,3
 mov bl,[cs:k_dark]
 call disc
 inc byte [cs:db_]
 mov al,[cs:db_]
 cmp al,[cs:nballs]
 jb .legend
 mov al,[cs:c_text]
 call set_text_color
 call ui_font
 mov ax,[cs:moves]
 mov bx,OY+54
 mov si,s_moves
 mov cx,s_moves_end-s_moves
 call num_line0
 mov al,[cs:par]
 xor ah,ah
 mov bx,OY+70
 mov si,s_par
 mov cx,s_par_end-s_par
 call num_line
 mov bx,[cs:level]
 mov al,[cs:best+bx-1]
 xor ah,ah
 mov bx,OY+86
 mov si,s_best
 mov cx,s_best_end-s_best
 call num_line
 ; status
 cmp byte [cs:won],0
 je .hints
 call big_font
 mov ax,PX
 mov bx,OY+104
 mov si,s_won
 mov cx,s_won_end-s_won
 call draw_text
 call ui_font
 mov ax,[cs:moves]
 cmp al,[cs:par]
 ja .notopt
 mov ax,PX
 mov bx,OY+126
 mov si,s_opt
 mov cx,s_opt_end-s_opt
 call draw_text
.notopt:
 mov si,s_won2
 mov cx,s_won2_end-s_won2
 call can_next
 jnc .sub
 mov si,s_last
 mov cx,s_last_end-s_last
.sub:
 mov ax,PX
 mov bx,OY+142
 call draw_text
 jmp draw_pad
.hints:
 mov bx,OY+112
 mov si,hints
.hint:
 xor cx,cx
 mov cl,[cs:si]
 jcxz .hints_done
 inc si
 mov ax,PX
 push si
 push cx
 push bx
 call draw_text
 pop bx
 pop cx
 pop si
 add si,cx
 add bx,16
 jmp .hint
.hints_done:
 jmp draw_pad

; The arrow pad: four buttons in the colour of the track with arrows.
; Pfeilfeld: Die vier gueltigen Zellen aus padmap als Quadrate in Bahnfarbe
; malen, den Pfeil darin in Hintergrundfarbe aus acht Zeilen bzw. Spalten
; zusammensetzen: SI ist die halbe Breite der laufenden Zeile, die Spitze
; liegt 4 Pixel ueber der Mitte (Gestaltungswerte). Richtung entscheidet nur,
; welche Koordinate fest und welche wachsend ist.
draw_pad:
 xor si,si
.cell:
 mov al,[cs:padmap+si]
 cmp al,0xff
 je .cn
 mov [cs:pdir],al
 mov ax,si
 mov bl,3
 div bl                          ; AL = row, AH = column
 push ax
 mov al,ah
 mov bl,PADC
 mul bl
 add ax,PADX
 mov [cs:gx],ax
 pop ax
 mov bl,PADC
 mul bl
 add ax,PADY
 mov [cs:gy],ax
 push si
 mov al,[cs:c_track]
 call set_area
 mov ax,[cs:gx]
 inc ax
 mov bx,[cs:gy]
 inc bx
 mov cx,ax
 add cx,PADC-2
 mov dx,bx
 add dx,PADC-2
 call fill_rect
 mov al,[cs:c_bg]
 call set_area
 ; arrow: 8 rows (or columns), the tip 4 pixels beyond the middle
 mov word [cs:cdy],0
.row:
 mov si,[cs:cdy]                 ; SI = half width of this row
 mov ax,[cs:gx]
 add ax,PADC/2
 mov bx,[cs:gy]
 add bx,PADC/2
 mov dl,[cs:pdir]
 cmp dl,1
 je .aup
 cmp dl,3
 je .adown
 cmp dl,2
 je .aleft
 add ax,4                        ; right
 sub ax,si
 jmp .acol
.aleft:
 sub ax,4
 add ax,si
.acol:
 sub bx,si
 mov cx,ax
 inc cx
 mov dx,bx
 add dx,si
 add dx,si
 inc dx
 jmp .afill
.aup:
 sub bx,4
 add bx,si
 jmp .arow
.adown:
 add bx,4
 sub bx,si
.arow:
 sub ax,si
 mov dx,bx
 inc dx
 mov cx,ax
 add cx,si
 add cx,si
 inc cx
.afill:
 call fill_rect
 inc word [cs:cdy]
 cmp word [cs:cdy],8
 jb .row
 pop si
.cn:
 inc si
 cmp si,9
 jb .cell
 ret

; ---------------------------------------------------------------- progress
; STATE\SARKWO.SAV: 'S','K', highest unlocked level, current level, then
; the fewest moves for every level (0 = not solved yet).
; Fortschrittsdatei: Erst ins Hauptverzeichnis (Kern 76, AX=0), dann in STATE
; wechseln; schlaegt das fehl, bleibt die Datei im Hauptverzeichnis.
; load_progress prueft Kennung 'SK' und ob maxlevel/level im gueltigen Bereich
; liegen, bevor es die Rekorde uebernimmt; eine fremde oder kaputte Datei wird
; so ignoriert. save_progress schreibt denselben Aufbau immer komplett neu.
goto_state:
 mov ax,0
 KCALL 76
 mov bx,0
 mov dx,statedir
 KCALL 51                        ; FileSetCurrentPath
 ret

load_progress:
 push ds
 push cs
 pop ds
 mov word [savebuf],0
 call goto_state
 mov al,0xc0
 mov dx,savename
 KCALL 52                        ; FileOpen
 jc .out
 push ax
 mov bx,ax
 mov al,0
 mov cx,SAVELEN
 mov dx,savebuf
 KCALL 58                        ; FileRead
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
 cmp word [savebuf],'SK'
 jne .out
 mov ax,[savebuf+2]
 cmp ax,1
 jb .out
 cmp ax,NLEVELS
 ja .out
 mov [maxlevel],ax
 mov bx,[savebuf+4]
 cmp bx,1
 jb .out
 cmp bx,ax
 ja .out
 mov [level],bx
 mov cx,NLEVELS
 xor bx,bx
.b:
 mov al,[savebuf+6+bx]
 mov [best+bx],al
 inc bx
 loop .b
.out:
 pop ds
 ret

save_progress:
 push ds
 push cs
 pop ds
 call goto_state
 mov word [savebuf],'SK'
 mov ax,[maxlevel]
 mov [savebuf+2],ax
 mov ax,[level]
 mov [savebuf+4],ax
 mov cx,NLEVELS
 xor bx,bx
.b:
 mov al,[best+bx]
 mov [savebuf+6+bx],al
 inc bx
 loop .b
 mov ah,1
 mov al,0xc1
 mov cx,0
 mov dx,savename
 KCALL 53                        ; FileCreate
 jc .out
 push ax
 mov bx,ax
 mov cx,SAVELEN
 mov ax,0
 mov dx,savebuf
 KCALL 59                        ; FileWrite
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
.out:
 pop ds
 ret

; ---------------------------------------------------------------- data
%macro LINE 1+
 db %%e-%%s
%%s: db %1
%%e:
%endmacro

title: db 'Sarkwo'
title_end:
s_level: db 'Level '
s_level_end:
%ifdef LANG_EN
s_of: db ' of '
s_of_end:
s_moves: db 'Moves: '
s_moves_end:
s_par: db 'Optimal: '
s_par_end:
s_best: db 'Your best: '
s_best_end:
s_won: db 'Well done!'
s_won_end:
s_opt: db 'With the fewest moves possible!'
s_opt_end:
s_won2: db 'Click or N: next level'
s_won2_end:
s_last: db 'All levels solved! Click: again'
s_last_end:
hints:
 LINE 'Arrow keys, the arrows below or'
 LINE 'a click beside the middle of the'
 LINE 'track push ALL balls that way.'
 LINE 'Every ball onto its own dot.'
 LINE 'U: undo   R: restart   N/P: level'
 db 0
%else
s_of: db ' von '
s_of_end:
s_moves: db 'Z',0x9F,'ge: '
s_moves_end:
s_par: db 'Optimal: '
s_par_end:
s_best: db 'Dein Rekord: '
s_best_end:
s_won: db 'Geschafft!'
s_won_end:
s_opt: db 'Mit der kleinsten Zugzahl!'
s_opt_end:
s_won2: db 'Klick oder N: n',0x8A,'chstes Level'
s_won2_end:
s_last: db 'Alles gel',0x9A,'st! Klick: noch einmal'
s_last_end:
hints:
 LINE 'Pfeiltasten, die Pfeile unten oder'
 LINE 'ein Klick neben die Mitte der Bahn'
 LINE 'schieben ALLE Kugeln dorthin.'
 LINE 'Jede Kugel auf ihren Punkt!'
 LINE 'U: Zug zur',0x9F,'ck  R: neu  N/P: Level'
 db 0
%endif

%ifdef LANG_EN
savename: db 'SARKWOEN.SAV',0
%else
savename: db 'SARKWO.SAV',0
%endif
statedir: db 'STATE',0

; directions: 0 right, 1 up, 2 left, 3 down (link bits 1, 2, 4, 8)
dbit:  db 1, 2, 4, 8
ddel:  db 1, 0xff, 0xff, 1          ; times the row length for up and down
; ball colours: red, yellow, blue, green, pink, orange (brown)
col_light: db 12, 14, 9, 10, 13, 6
col_dark:  db 4, 6, 1, 2, 5, 4
; themes: background, track, text, (unused)
seenoff: dw 0, MAXN, 2*MAXN, 3*MAXN, 4*MAXN
popcnt:  db 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
padmap:  db 0xff, 1, 0xff, 2, 0xff, 0, 0xff, 3, 0xff   ; 3 x 3 cells
themes:
 db 11, 8, 0, 0                     ; light cyan
 db 3, 15, 15, 15                   ; dark cyan, white lines
 db 15, 8, 0, 0                     ; white
 db 1, 7, 15, 15                    ; dark blue

%include "levels.inc"

seed:     dw 0x1234
level:    dw 1
maxlevel: dw 1
inited:   db 0
won:      db 0
rows:     db 5
cols:     db 5
nballs:   db 0
par:      db 0
moves:    dw 0
usp:      dw 0
pitch:    dw 40
thick:    dw 4
rball:    dw 16
rhole:    dw 6
rdot:     dw 10
rnode:    dw 7
bx0:      dw 0
by0:      dw 0
boardw:   dw 0
boardh:   dw 0
c_bg:     db 11
c_track:  db 8
c_text:   db 0
k_light:  db 0
k_dark:   db 0
tmp_r:    db 0
tmp_c:    db 0
sdir:     db 0
slen:     db 0
dp:       db 0
nodash:   db 0
dl_:      db 0
db_:      db 0
gx:       dw 0
gy:       dw 0
lx:       dw 0
ly:       dw 0
ccx:      dw 0
ccy:      dw 0
crad:     dw 0
crr:      dw 0
cdy:      dw 0
gstate:   dw 0
sv_ods:   dw 0
sv_osi:   dw 0
blen:     dw 0
buf:      times 48 db 0
bpos:     times MAXB db 0
bcol:     times MAXB db 0
tpos:     times MAXB db 0
best:     times NLEVELS db 0
savebuf:  times SAVELEN db 0
ustack:   times UMAX*MAXB db 0
links:    times MAXN db 0
occ:      times MAXN db 0
tgt:      times MAXN db 0
pd:       db 0
pdir:     db 0
pmoved:   db 0
pchanged: db 0
pany:     db 0
head:     times MAXB db 0
moving:   times MAXB db 0
want:     times MAXB db 0
wdir:     times MAXB db 0
oldp:     times MAXB db 0
upos:     times MAXB db 0
seen:     times MAXB*MAXN db 0
%include "berkwidth.inc"
%include "logo.inc"
G1_FINISH
