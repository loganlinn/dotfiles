;; Fennel source of the Rex config. `mise run rex:build` compiles this file to
;; config/rex/init_fnl.lua. config/rex/init.lua loads that file in place of
;; itself when its use_fnl switch is true.
;; The macros run in the Fennel compiler: each binding in the output is a flat
;; rex.bind call.
(import-macros {: def! : bind! : bind-each!} :macros)

;; Semantic modifiers. Write $name in a key. Later defs may use earlier ones.
(def! {:mod :ctrl+shift
       :leader :$mod+space
       :session :cmd+shift+ctrl
       :float :cmd+alt})

;; Plugin setup and custom actions stay plain Lua in config/rex/.
(require :plugins)
(require :actions)

(bind! {:$leader {:space :sex_pick
                  :l :sex_last
                  :a :sex_activity
                  :r {:s :rename_session_from_pane
                      :t [:rename_tab_from_branch {:prompt true}]
                      :shift+t :rename_tabs_from_branch}
                  :z :new_zoxide_session}})

;; Hint pattern sets.
(def! {:urls "url,markdown-url" :paths "path,quoted-path,file-line"})

;; The hint() helper of the Lua config, as a macro: a tree of {key patterns}
;; under mod, one call per action.
(macro hints! [action tree]
  `(bind-each! ,tree
               {:$mod+$1 [:rex_fingers {:patterns :$2 :main_action ,action}]}))

(hints! ":open:" {:e "$urls,$paths"
                  :o {:e :$urls :f :$paths :i :$paths :n :file-line}
                  :p {:shift+e :$urls :shift+f :$paths}})

(hints! ":paste:" {:f :$paths
                   :p {:a "ip,ipv6"
                       :e :$urls
                       :f :$paths
                       :h :sha
                       :i "ip,ipv6"
                       :n :file-line
                       :p :digit
                       :u :uuid
                       :v :semver
                       :y :$urls}})

(hints! ":copy:" {:y {:e :$urls
                      :f :$paths
                      :h :sha
                      :i "ip,ipv6"
                      :n :file-line
                      :u :uuid
                      :v :semver}})

(bind! {:$mod+y {:c :copy_last_command
                 :r {:b :pane.copy_id
                     :s :copy_session_id}}})

;; Sessions
(bind! {:$session+ {"[" :session.previous "]" :session.next}})

;; (bind-each! {:1 1 :2 2 :3 3 :4 4 :5 5 :6 6 :7 7 :8 8 :9 9 :0 10}
;;             {:$session+$1 [:session.select {:index :$2}]})

;; Tabs
(bind! {:$mod+ {:t :client.tab.new
                "[" :client.tab.previous
                "]" :client.tab.next
                :. [:client.tab.move {:direction :forward}]
                "," [:client.tab.move {:direction :backward}]}})

(bind-each! {:1 1 :2 2 :3 3 :4 4 :5 5 :6 6 :7 7 :8 8 :9 9 :0 10}
            {:cmd+$1 [:client.tab.goto {:index :$2}]})

(bind-each! {:1 1 :2 2 :3 3 :4 4 :5 5 :6 6 :7 7 :8 8}
            {:$mod+$1 [:client.tab.goto {:index :$2}]})

;; Client
(bind! {:$mod+f2 :client.palette.toggle
        [:$mod+f5 :shift+cmd+r] :client.config.reload
        :$mod+f11 :client.window.fullscreen.toggle
        :shift+cmd+ {:- :client.font.decrease :0 :client.font.reset}})

;; Panes
(bind! {:$mod+ {:c :pane.copy
                :v :pane.paste
                :w :pane.close
                :z :pane.zoom
                :backspace :pane.balance
                :d {:enter :pane.move_to_new_tab
                    :shift+t :client.tab.move_to_new_window}}
        [:$mod+enter :cmd+enter] :pane.split.auto})

(bind-each! {:h :left :j :down :k :up :l :right}
            {:$mod+$1 [:pane.focus {:direction :$2}]})

(bind-each! [:left :down :up :right] {:cmd+$1 :pane.split.$1})
;; Arrows resize the opposite edge.
(bind-each! {:left :right :down :up :up :down :right :left}
            {:$mod+$1 [:pane.resize {:direction :$2}]})

;; Floating panes
(bind! {:$float+ {:shift+enter :pane.new_floating
                  :enter :pane.float
                  :m :pane.minimize_floating
                  :shift+m :pane.minimize_all_floating}})

;; kitty keyboard mode WIN, named win here: Rex mode names are lowercase
;; (--on-unknown=beep: other keys do nothing). Escape leaves it by default.
;; (bind! {:$mod+q [:client.mode.enter {:name :win}]
;;         :win/ {[:$mod+q :ctrl+c :ctrl+g :q] :client.mode.exit
;;                :b [:pane.move {:direction :down}]
;;                :s [:pane.resize {:amount 2 :direction :up}]
;;                [:ctrl+x :x] :pane.close}})
;; (bind-each! {:h :left :j :down :k :up :l :right}
;;             {:win/ {:$1 [:pane.focus {:direction :$2}]
;;                     :shift+$1 [:pane.move {:direction :$2}]}})
;; (bind-each! [[:h 4 :left] [:j 2 :down] [:k 2 :up] [:l 4 :right]]
;;             {:win/ctrl+$1 [:pane.resize {:amount :$2 :direction :$3}]})
;; (rex.mode :win {:exclusive true})
