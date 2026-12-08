;; fennel-ls: macro-file
;; Compile-time keymap DSL for Rex. This module runs only inside the Fennel
;; compiler: init.lua receives flat rex.bind calls and nothing else.

(local defs {})

(fn ordered [t]
  "Keys of a table literal in source order. pairs would shuffle init.lua."
  ;; shortcut: reads the parser's key metadata, recheck when upgrading fennel.lua
  (or (?. (getmetatable t) :keys)
      ;; a table built by a backtick has no metadata: sort for a stable order
      (doto (icollect [k (pairs t)] k)
        (table.sort #(< (tostring $1) (tostring $2))))))

(fn lookup [name row]
  "A number is a row value of bind-each!. Any other name is a def!."
  (let [n (tonumber name)
        v (if n (. row n) (. defs name))]
    (assert (not= nil v) (.. "$" name " is not defined"))
    v))

(fn subst [x row]
  "Fill every $name and $1 $2 ... in keys, actions and args. A string that is
exactly one reference keeps the value's type, so {:index :$2} stays a number."
  ;; shortcut: no escape for a literal $word, add one when a binding needs it
  (if (= (type x) :string)
      (let [name (x:match "^%$([%w_]+)$")]
        (if name
            (lookup name row)
            (pick-values 1 (x:gsub "%$([%w_]+)" #(tostring (lookup $1 row))))))
      (sequence? x)
      (setmetatable (icollect [_ v (ipairs x)] (subst v row)) (getmetatable x))
      (table? x)
      (let [keys []
            t {}]
        (each [_ k (ipairs (ordered x))]
          (let [k2 (subst k row)]
            (table.insert keys k2)
            (tset t k2 (subst (. x k) row))))
        (setmetatable t {: keys}))
      x))

(fn join [prefix key]
  "A prefix ending in + > / is glued on. Any other prefix is a key: a chord."
  (if (= prefix "") key
      (prefix:match "[+>/]$") (.. prefix key)
      (.. prefix ">" key)))

(fn leaves [out prefix tree]
  "Flatten a tree to [key value] pairs. A nested table extends its key."
  (each [_ k (ipairs (ordered tree))]
    (let [v (. tree k)]
      (each [_ key (ipairs (if (sequence? k) k [k]))]
        (let [full (join prefix key)]
          (if (and (table? v) (not (sequence? v)))
              (leaves out full v)
              (table.insert out [full v]))))))
  out)

(fn binds [out tree]
  "Add one rex.bind call per leaf of tree to out."
  (each [_ [key act] (ipairs (leaves [] "" tree))]
    (table.insert out (if (sequence? act)
                          `(rex.bind ,key ,(unpack act))
                          `(rex.bind ,key ,act)))))

(fn rows [source]
  "A tree gives a [key value] row per leaf. A [...] list gives its items."
  (if (sequence? source)
      (icollect [_ item (ipairs source)]
        (if (sequence? item) item [item]))
      (leaves [] "" source)))

(fn def! [new]
  "Name values such as modifiers. Write $name in any key, action or arg to
use one. Later defs may use earlier ones."
  (each [_ name (ipairs (ordered new))]
    (tset defs name (subst (. new name) [])))
  nil)

(fn bind! [tree]
  "{key action}. An action is a name or [name args]. A [k1 k2] key binds
several keys to one action. A nested table extends its key."
  (let [out []]
    (binds out (subst tree []))
    `(do
       ,(unpack out))))

(fn bind-each! [source template]
  "bind! the template once per row of source, with $1 $2 ... filled in."
  (let [out []]
    (each [_ row (ipairs (rows (subst source [])))]
      (binds out (subst template row)))
    `(do
       ,(unpack out))))

{: def! : bind! : bind-each!}
