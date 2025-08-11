;; BlueRatio: Bitcoin-Backed Ocean Current Synthetic Assets
;; Core contract that allows users to channel ocean current synthetic assets backed by Bitcoin

(define-constant tide-master tx-sender)
(define-constant err-master-only (err u400))
(define-constant err-insufficient-flow (err u401))
(define-constant err-minimum-channel (err u402))
(define-constant err-maximum-channel (err u403))
(define-constant err-invalid-current (err u404))
(define-constant err-unstable-depth (err u405))
(define-constant err-harbor-not-found (err u406))
(define-constant err-unauthorized-navigator (err u407))
(define-constant err-stagnant-tide (err u408))
(define-constant err-current-blocked (err u409))
(define-constant err-harbor-still-flowing (err u410))
(define-constant err-invalid-tribute (err u411))
(define-constant err-ocean-council-only (err u412))
(define-constant err-depth-reader-only (err u413))
(define-constant err-waters-calm (err u414))
(define-constant err-tide-cycle (err u415))

;; Define minimum depth ratio (125%)
(define-constant min-depth-ratio u125)

;; Define minimum and maximum channel amounts
(define-constant min-channel-amount u75000000) ;; 0.75 STX
(define-constant max-channel-amount u15000000000000) ;; 150,000 STX

;; Tide reading time in blocks
(define-constant tide-reading-blocks u180) ;; ~30 hours

;; Protocol tribute settings (basis points - 100 = 1%)
(define-data-var channeling-tribute uint u35) ;; 0.35% tribute on channeling
(define-data-var releasing-tribute uint u20) ;; 0.2% tribute on releasing
(define-data-var turbulence-penalty uint u400) ;; 4% penalty on turbulence

;; Protocol ocean treasury tracking
(define-data-var total-ocean-treasury uint u0)

;; Waters state control
(define-data-var waters-calm bool false)

;; Ocean Council control
(define-map authorized-ocean-council 
  { councilor: principal }
  { can-adjust-tides: bool }
)

;; Depth Reader control
(define-map authorized-depth-readers
  { reader: principal }
  { can-measure-depths: bool }
)

;; Tide cycles for operations (in blocks)
(define-data-var releasing-tide-cycle uint u8) ;; ~80 minutes

;; Define supported ocean currents
(define-map supported-currents
  { current-id: (string-ascii 10) }
  { 
    is-flowing: bool,
    salinity: uint
  }
)

;; Define depth measurement directly in this contract
(define-map current-depths
  { current-id: (string-ascii 10) }
  {
    depth: uint,
    last-measured: uint,
    reader: principal
  }
)

;; Track user harbors
(define-map user-harbors
  { navigator: principal, current-id: (string-ascii 10) }
  {
    flow-reserve: uint,
    current-shares: uint,
    harbor-established: uint,
    last-tide-shift: uint
  }
)

;; Keep track of total amounts
(define-map current-aggregates
  { current-id: (string-ascii 10) }
  {
    total-flow: uint,
    total-shares: uint
  }
)

;; Contract ocean council functions

;; Add a councilor
(define-public (appoint-ocean-councilor (councilor principal))
  (begin
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (map-set authorized-ocean-council
      { councilor: councilor }
      { can-adjust-tides: true }
    )
    (ok true)
  )
)

;; Remove a councilor
(define-public (dismiss-ocean-councilor (councilor principal))
  (begin
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (map-delete authorized-ocean-council { councilor: councilor })
    (ok true)
  )
)

;; Add a depth reader
(define-public (certify-depth-reader (reader principal))
  (begin
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (map-set authorized-depth-readers
      { reader: reader }
      { can-measure-depths: true }
    )
    (ok true)
  )
)

;; Remove a depth reader
(define-public (revoke-depth-reader (reader principal))
  (begin
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (map-delete authorized-depth-readers { reader: reader })
    (ok true)
  )
)

;; Emergency calm waters
(define-public (set-waters-state (calm bool))
  (begin
    (asserts! (is-authorized-councilor) err-ocean-council-only)
    (var-set waters-calm calm)
    (ok calm)
  )
)

;; Update protocol tributes
(define-public (adjust-ocean-tributes (new-channeling-tribute uint) (new-releasing-tribute uint) (new-turbulence-penalty uint))
  (begin
    (asserts! (is-authorized-councilor) err-ocean-council-only)
    ;; Validate tribute ranges (max 4% for regular fees, max 8% for turbulence)
    (asserts! (and (<= new-channeling-tribute u400) (<= new-releasing-tribute u400)) err-invalid-tribute)
    (asserts! (<= new-turbulence-penalty u800) err-invalid-tribute)
    
    (var-set channeling-tribute new-channeling-tribute)
    (var-set releasing-tribute new-releasing-tribute)
    (var-set turbulence-penalty new-turbulence-penalty)
    (ok true)
  )
)

;; Update tide cycles
(define-public (modulate-tide-cycles (new-releasing-tide-cycle uint))
  (begin
    (asserts! (is-authorized-councilor) err-ocean-council-only)
    (var-set releasing-tide-cycle new-releasing-tide-cycle)
    (ok true)
  )
)

;; Withdraw ocean treasury
(define-public (drain-ocean-treasury (beneficiary principal))
  (let
    (
      (treasury-amount (var-get total-ocean-treasury))
    )
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (asserts! (> treasury-amount u0) err-insufficient-flow)
    
    ;; Reset treasury
    (var-set total-ocean-treasury u0)
    
    ;; Transfer treasury to beneficiary
    (try! (as-contract (stx-transfer? treasury-amount (as-contract tx-sender) beneficiary)))
    
    (ok treasury-amount)
  )
)

;; Initialize supported ocean currents
(define-public (establish-current (current-id (string-ascii 10)) (salinity uint))
  (begin
    (asserts! (is-eq tx-sender tide-master) err-master-only)
    (map-set supported-currents
      { current-id: current-id }
      {
        is-flowing: true,
        salinity: salinity
      }
    )
    (map-set current-aggregates
      { current-id: current-id }
      {
        total-flow: u0,
        total-shares: u0
      }
    )
    (ok true)
  )
)

;; Update depth measurement (can be done by tide master or authorized depth readers)
(define-public (measure-depth (current-id (string-ascii 10)) (depth uint))
  (let
    (
      (current (unwrap! (get-current-info current-id) err-invalid-current))
      (current-depth-data (default-to 
                            { depth: u0, last-measured: u0, reader: tide-master }
                            (map-get? current-depths { current-id: current-id })))
    )
    ;; Check if depth reader is authorized
    (asserts! (is-authorized-depth-reader) err-depth-reader-only)
    (asserts! (is-eq (get is-flowing current) true) err-invalid-current)
    
    ;; Set the new depth
    (map-set current-depths
      { current-id: current-id }
      {
        depth: depth,
        last-measured: stacks-block-height,
        reader: tx-sender
      }
    )
    
    (ok depth)
  )
)

;; Get depth from the internal measurement feed
(define-read-only (get-current-depth (current-id (string-ascii 10)))
  (let
    (
      (depth-data (unwrap! (map-get? current-depths { current-id: current-id }) err-invalid-current))
      (last-measured (get last-measured depth-data))
      (measurement-age (- stacks-block-height last-measured))
    )
    ;; Check if depth is fresh enough
    (asserts! (< measurement-age tide-reading-blocks) err-stagnant-tide)
    
    (ok {
      depth: (get depth depth-data),
      last-measured: last-measured
    })
  )
)

;; Helper to calculate tribute
(define-read-only (calculate-tribute (amount uint) (tribute-rate uint))
  (/ (* amount tribute-rate) u10000)
)

;; Channel new synthetic ocean current position
(define-public (channel-current-shares 
    (current-id (string-ascii 10)) 
    (flow-amount uint) 
    (share-amount uint))
  (let
    (
      (current (unwrap! (get-current-info current-id) err-invalid-current))
      (depth-result (unwrap! (get-current-depth current-id) err-invalid-current))
      (current-depth (get depth depth-result))
      (tribute-amount (calculate-tribute flow-amount (var-get channeling-tribute)))
      (effective-flow (- flow-amount tribute-amount))
      (flow-value (* effective-flow u100000000))
      (share-value (* share-amount current-depth))
      (depth-ratio (/ (* flow-value u100) share-value))
      (navigator-key { navigator: tx-sender, current-id: current-id })
      (current-key { current-id: current-id })
      (existing-aggregates (default-to { total-flow: u0, total-shares: u0 } 
                      (map-get? current-aggregates current-key)))
      (existing-harbor (map-get? user-harbors navigator-key))
    )
    ;; Check if waters are calm
    (asserts! (not (var-get waters-calm)) err-waters-calm)
    
    ;; Check if share position would be valid
    (asserts! (>= share-amount min-channel-amount) err-minimum-channel)
    (asserts! (<= share-amount max-channel-amount) err-maximum-channel)
    (asserts! (>= depth-ratio min-depth-ratio) err-insufficient-flow)
    (asserts! (is-eq (get is-flowing current) true) err-invalid-current)
    
    ;; Transfer flow from user to contract
    (try! (stx-transfer? flow-amount tx-sender (as-contract tx-sender)))
    
    ;; Update ocean treasury
    (var-set total-ocean-treasury (+ (var-get total-ocean-treasury) tribute-amount))
    
    ;; Create or update harbor
    (match existing-harbor
      existing-pos ;; Update existing harbor
      (map-set user-harbors
        navigator-key
        {
          flow-reserve: (+ (get flow-reserve existing-pos) effective-flow),
          current-shares: (+ (get current-shares existing-pos) share-amount),
          harbor-established: (get harbor-established existing-pos),
          last-tide-shift: stacks-block-height
        }
      )
      ;; Create new harbor
      (map-set user-harbors
        navigator-key
        {
          flow-reserve: effective-flow,
          current-shares: share-amount,
          harbor-established: stacks-block-height,
          last-tide-shift: stacks-block-height
        }
      )
    )
    
    ;; Update current aggregates
    (map-set current-aggregates
      current-key
      {
        total-flow: (+ (get total-flow existing-aggregates) effective-flow),
        total-shares: (+ (get total-shares existing-aggregates) share-amount)
      }
    )
    
    ;; Return success
    (ok share-amount)
  )
)

;; Add flow to an existing harbor
(define-public (strengthen-harbor (current-id (string-ascii 10)) (amount uint))
  (let
    (
      (navigator-key { navigator: tx-sender, current-id: current-id })
      (harbor (unwrap! (map-get? user-harbors navigator-key) err-harbor-not-found))
      (current-key { current-id: current-id })
      (existing-aggregates (default-to { total-flow: u0, total-shares: u0 }
                      (map-get? current-aggregates current-key)))
      (new-flow-reserve (+ (get flow-reserve harbor) amount))
    )
    ;; Check if waters are calm
    (asserts! (not (var-get waters-calm)) err-waters-calm)
    
    ;; Transfer additional flow
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update harbor
    (map-set user-harbors
      navigator-key
      {
        flow-reserve: new-flow-reserve,
        current-shares: (get current-shares harbor),
        harbor-established: (get harbor-established harbor),
        last-tide-shift: stacks-block-height
      }
    )
    
    ;; Update current aggregates
    (map-set current-aggregates
      current-key
      {
        total-flow: (+ (get total-flow existing-aggregates) amount),
        total-shares: (get total-shares existing-aggregates)
      }
    )
    
    (ok new-flow-reserve)
  )
)

;; Release current shares and reclaim flow
(define-public (release-current-shares (current-id (string-ascii 10)) (share-amount uint))
  (let
    (
      (navigator-key { navigator: tx-sender, current-id: current-id })
      (harbor (unwrap! (map-get? user-harbors navigator-key) err-harbor-not-found))
      (current-key { current-id: current-id })
      (existing-aggregates (default-to { total-flow: u0, total-shares: u0 }
                       (map-get? current-aggregates current-key)))
      (harbor-shares (get current-shares harbor))
      (harbor-flow (get flow-reserve harbor))
      (last-tide-shift (get last-tide-shift harbor))
      (blocks-since-tide-shift (- stacks-block-height last-tide-shift))
    )
    ;; Check if waters are calm
    (asserts! (not (var-get waters-calm)) err-waters-calm)
    
    ;; Check releasing tide cycle
    (asserts! (>= blocks-since-tide-shift (var-get releasing-tide-cycle)) err-tide-cycle)
    
    ;; Check if user has enough shares
    (asserts! (<= share-amount harbor-shares) err-insufficient-flow)
    
    ;; Calculate flow to return based on the proportion of shares being released
    (let
      (
        (release-ratio (/ (* share-amount u100000000) harbor-shares))
        (flow-to-return (/ (* harbor-flow release-ratio) u100000000))
        (tribute-amount (calculate-tribute flow-to-return (var-get releasing-tribute)))
        (net-flow-return (- flow-to-return tribute-amount))
        (remaining-shares (- harbor-shares share-amount))
        (remaining-flow (- harbor-flow flow-to-return))
      )
      ;; Update ocean treasury
      (var-set total-ocean-treasury (+ (var-get total-ocean-treasury) tribute-amount))
      
      ;; If releasing all, delete the harbor
      (if (is-eq remaining-shares u0)
        (begin
          (map-delete user-harbors navigator-key)
          
          ;; Update current aggregates
          (map-set current-aggregates
            current-key
            {
              total-flow: (- (get total-flow existing-aggregates) harbor-flow),
              total-shares: (- (get total-shares existing-aggregates) harbor-shares)
            }
          )
        )
        (begin
          ;; Update harbor with remaining amounts
          (map-set user-harbors
            navigator-key
            {
              flow-reserve: remaining-flow,
              current-shares: remaining-shares,
              harbor-established: (get harbor-established harbor),
              last-tide-shift: stacks-block-height
            }
          )
          
          ;; Update current aggregates
          (map-set current-aggregates
            current-key
            {
              total-flow: (- (get total-flow existing-aggregates) flow-to-return),
              total-shares: (- (get total-shares existing-aggregates) share-amount)
            }
          )
        )
      )
      
      ;; Transfer flow back to user
      (try! (as-contract (stx-transfer? net-flow-return (as-contract tx-sender) tx-sender)))
      
      (ok {
        shares-released: share-amount,
        flow-returned: net-flow-return,
        tribute-paid: tribute-amount
      })
    )
  )
)

;; Get depth ratio helper function
(define-read-only (calculate-depth-ratio (flow-amount uint) (share-amount uint) (current-depth uint))
  (let
    (
      (flow-value (* flow-amount u100000000))
      (share-value (* share-amount current-depth))
    )
    (/ (* flow-value u100) share-value)
  )
)

;; Helper functions for internal authorization checks
(define-read-only (is-authorized-councilor)
  (or 
    (is-eq tx-sender tide-master)
    (is-some (map-get? authorized-ocean-council { councilor: tx-sender }))
  )
)

(define-read-only (is-authorized-depth-reader)
  (or 
    (is-eq tx-sender tide-master)
    (is-some (map-get? authorized-depth-readers { reader: tx-sender }))
  )
)

;; Read-only functions for UI
(define-read-only (get-harbor (navigator principal) (current-id (string-ascii 10)))
  (map-get? user-harbors { navigator: navigator, current-id: current-id })
)

;; Get harbor info for a navigator
(define-read-only (get-harbor-info (navigator principal) (current-id (string-ascii 10)))
  (let
    (
      (harbor (unwrap! (map-get? user-harbors { navigator: navigator, current-id: current-id }) err-harbor-not-found))
    )
    (ok {
      flow-reserve: (get flow-reserve harbor),
      current-shares: (get current-shares harbor),
      harbor-established: (get harbor-established harbor),
      last-tide-shift: (get last-tide-shift harbor)
    })
  )
)

;; Public function that can be called to check the depth ratio
(define-public (check-depth-ratio (navigator principal) (current-id (string-ascii 10)))
  (let
    (
      (harbor (unwrap! (map-get? user-harbors { navigator: navigator, current-id: current-id }) err-harbor-not-found))
      (depth-result (unwrap! (get-current-depth current-id) err-invalid-current))
      (current-depth (get depth depth-result))
    )
    (ok (calculate-depth-ratio 
          (get flow-reserve harbor) 
          (get current-shares harbor) 
          current-depth))
  )
)

(define-read-only (get-current-info (current-id (string-ascii 10)))
  (map-get? supported-currents { current-id: current-id })
)

(define-read-only (get-current-stats (current-id (string-ascii 10)))
  (map-get? current-aggregates { current-id: current-id })
)

(define-read-only (get-current-depth-reading (current-id (string-ascii 10)))
  (map-get? current-depths { current-id: current-id })
)

;; Protocol info functions
(define-read-only (get-ocean-treasury)
  (var-get total-ocean-treasury)
)

(define-read-only (get-tribute-rates)
  {
    channeling-tribute: (var-get channeling-tribute),
    releasing-tribute: (var-get releasing-tribute),
    turbulence-penalty: (var-get turbulence-penalty)
  }
)

(define-read-only (get-ocean-settings)
  {
    calm: (var-get waters-calm),
    min-depth-ratio: min-depth-ratio,
    releasing-tide-cycle: (var-get releasing-tide-cycle),
    tide-reading: tide-reading-blocks
  }
)