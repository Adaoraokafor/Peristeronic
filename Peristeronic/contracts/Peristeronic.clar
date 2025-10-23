;; Peristeronic - Weather Derivatives Protocol
;; A decentralized weather derivatives platform for agricultural and energy sector risk management
;; Version: 1.0.0

;; ===================================
;; Constants and Error Codes
;; ===================================

;; Contract Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant PROTOCOL-FEE u250) ;; 2.5% in basis points
(define-constant BASIS-POINTS u10000)
(define-constant MIN-STRIKE-DISTANCE u5) ;; Minimum 5% difference between strikes
(define-constant MAX-CONTRACT-DURATION u365) ;; Maximum 365 days
(define-constant MIN-CONTRACT-DURATION u7) ;; Minimum 7 days
(define-constant ORACLE-DISPUTE-WINDOW u144) ;; ~24 hours in blocks
(define-constant MAX-ORACLE-STALENESS u1008) ;; ~7 days in blocks
(define-constant COLLATERAL-RATIO u15000) ;; 150% collateralization in basis points
(define-constant LIQUIDATION-THRESHOLD u12000) ;; 120% threshold
(define-constant LIQUIDATION-PENALTY u500) ;; 5% penalty

;; Error Codes
(define-constant ERR-UNAUTHORIZED (err u1000))
(define-constant ERR-INVALID-PARAMS (err u1001))
(define-constant ERR-CONTRACT-NOT-FOUND (err u1002))
(define-constant ERR-CONTRACT-EXPIRED (err u1003))
(define-constant ERR-CONTRACT-NOT-EXPIRED (err u1004))
(define-constant ERR-ALREADY-SETTLED (err u1005))
(define-constant ERR-INSUFFICIENT-FUNDS (err u1006))
(define-constant ERR-ORACLE-NOT-AUTHORIZED (err u1007))
(define-constant ERR-STALE-ORACLE-DATA (err u1008))
(define-constant ERR-DISPUTE-WINDOW-CLOSED (err u1009))
(define-constant ERR-ALREADY-DISPUTED (err u1010))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u1011))
(define-constant ERR-UNDERCOLLATERALIZED (err u1012))
(define-constant ERR-POSITION-NOT-FOUND (err u1013))
(define-constant ERR-INVALID-ORACLE-UPDATE (err u1014))
(define-constant ERR-CONTRACT-ACTIVE (err u1015))
(define-constant ERR-TRANSFER-FAILED (err u1016))
(define-constant ERR-ALREADY-CLAIMED (err u1017))
(define-constant ERR-NO-PAYOUT (err u1018))

;; ===================================
;; Data Variables
;; ===================================

(define-data-var contract-nonce uint u0)
(define-data-var protocol-treasury principal CONTRACT-OWNER)
(define-data-var protocol-paused bool false)
(define-data-var total-value-locked uint u0)

;; ===================================
;; Data Maps
;; ===================================

;; Weather derivative contract structure
(define-map weather-contracts
    uint ;; contract-id
    {
        contract-type: (string-ascii 20), ;; "call" or "put"
        weather-metric: (string-ascii 30), ;; "temperature", "rainfall", "wind-speed", "solar-radiation"
        location-id: (string-ascii 50), ;; Standardized location identifier
        strike-value: uint, ;; Strike price/value in basis points
        premium: uint, ;; Premium amount in STX
        notional-amount: uint, ;; Contract size in STX
        start-block: uint,
        expiry-block: uint,
        buyer: principal,
        seller: principal,
        oracle: principal,
        settled: bool,
        settlement-value: (optional uint),
        settlement-block: (optional uint),
        disputed: bool,
        payout-claimed: bool
    }
)

;; Oracle data feed structure
(define-map oracle-data
    {oracle: principal, metric: (string-ascii 30), location: (string-ascii 50)}
    {
        value: uint, ;; Current weather metric value
        timestamp: uint, ;; Block height of last update
        data-points: uint, ;; Number of data points averaged
        confidence: uint ;; Confidence score (0-10000 basis points)
    }
)

;; Authorized oracles registry
(define-map authorized-oracles
    principal
    {
        active: bool,
        reputation-score: uint, ;; 0-10000 basis points
        total-feeds: uint,
        successful-settlements: uint,
        disputed-settlements: uint
    }
)

;; Position tracking for collateral management
(define-map seller-positions
    {contract-id: uint, seller: principal}
    {
        collateral-locked: uint,
        collateral-ratio: uint,
        liquidatable: bool
    }
)

;; Buyer premium tracking
(define-map buyer-premiums
    {contract-id: uint, buyer: principal}
    {
        premium-paid: uint,
        timestamp: uint
    }
)

;; Dispute resolution tracking
(define-map disputes
    uint ;; contract-id
    {
        disputer: principal,
        dispute-block: uint,
        dispute-reason: (string-ascii 200),
        resolved: bool,
        resolution-block: (optional uint)
    }
)

;; ===================================
;; Authorization & Governance
;; ===================================

(define-read-only (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

(define-read-only (is-authorized-oracle (oracle principal))
    (default-to false (get active (map-get? authorized-oracles oracle)))
)

(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-UNAUTHORIZED)
        (ok (map-set authorized-oracles oracle {
            active: true,
            reputation-score: u8000,
            total-feeds: u0,
            successful-settlements: u0,
            disputed-settlements: u0
        }))
    )
)

(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-UNAUTHORIZED)
        (ok (map-set authorized-oracles oracle
            (merge (unwrap! (map-get? authorized-oracles oracle) ERR-ORACLE-NOT-AUTHORIZED)
                {active: false})
        ))
    )
)

(define-public (update-protocol-treasury (new-treasury principal))
    (begin
        (asserts! (is-contract-owner) ERR-UNAUTHORIZED)
        (ok (var-set protocol-treasury new-treasury))
    )
)

(define-public (toggle-protocol-pause)
    (begin
        (asserts! (is-contract-owner) ERR-UNAUTHORIZED)
        (ok (var-set protocol-paused (not (var-get protocol-paused))))
    )
)

;; ===================================
;; Oracle Data Management
;; ===================================

(define-public (update-oracle-data 
    (metric (string-ascii 30))
    (location (string-ascii 50))
    (value uint)
    (data-points uint)
    (confidence uint))
    (let
        (
            (oracle tx-sender)
            (oracle-info (unwrap! (map-get? authorized-oracles oracle) ERR-ORACLE-NOT-AUTHORIZED))
        )
        (asserts! (get active oracle-info) ERR-ORACLE-NOT-AUTHORIZED)
        (asserts! (<= confidence u10000) ERR-INVALID-PARAMS)
        (asserts! (> data-points u0) ERR-INVALID-PARAMS)
        
        ;; Update oracle data
        (map-set oracle-data
            {oracle: oracle, metric: metric, location: location}
            {
                value: value,
                timestamp: stacks-block-height,
                data-points: data-points,
                confidence: confidence
            }
        )
        
        ;; Update oracle stats
        (map-set authorized-oracles oracle
            (merge oracle-info {total-feeds: (+ (get total-feeds oracle-info) u1)})
        )
        
        (ok true)
    )
)

(define-read-only (get-oracle-data (oracle principal) (metric (string-ascii 30)) (location (string-ascii 50)))
    (map-get? oracle-data {oracle: oracle, metric: metric, location: location})
)

(define-read-only (is-oracle-data-fresh (oracle principal) (metric (string-ascii 30)) (location (string-ascii 50)))
    (match (map-get? oracle-data {oracle: oracle, metric: metric, location: location})
        data-entry (< (- stacks-block-height (get timestamp data-entry)) MAX-ORACLE-STALENESS)
        false
    )
)

;; ===================================
;; Contract Creation
;; ===================================

(define-public (create-weather-contract
    (contract-type (string-ascii 20))
    (weather-metric (string-ascii 30))
    (location-id (string-ascii 50))
    (strike-value uint)
    (premium uint)
    (notional-amount uint)
    (duration-blocks uint)
    (oracle principal)
    (seller principal))
    (let
        (
            (contract-id (var-get contract-nonce))
            (expiry-block (+ stacks-block-height duration-blocks))
            (required-collateral (/ (* notional-amount COLLATERAL-RATIO) BASIS-POINTS))
        )
        ;; Validation checks
        (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED)
        (asserts! (or (is-eq contract-type "call") (is-eq contract-type "put")) ERR-INVALID-PARAMS)
        (asserts! (>= duration-blocks MIN-CONTRACT-DURATION) ERR-INVALID-PARAMS)
        (asserts! (<= duration-blocks MAX-CONTRACT-DURATION) ERR-INVALID-PARAMS)
        (asserts! (> premium u0) ERR-INVALID-PARAMS)
        (asserts! (> notional-amount u0) ERR-INVALID-PARAMS)
        (asserts! (> strike-value u0) ERR-INVALID-PARAMS)
        (asserts! (is-authorized-oracle oracle) ERR-ORACLE-NOT-AUTHORIZED)
        (asserts! (is-oracle-data-fresh oracle weather-metric location-id) ERR-STALE-ORACLE-DATA)
        
        ;; Transfer premium from buyer to contract
        (unwrap! (stx-transfer? premium tx-sender (as-contract tx-sender)) ERR-TRANSFER-FAILED)
        
        ;; Transfer collateral from seller to contract
        (unwrap! (stx-transfer? required-collateral seller (as-contract tx-sender)) ERR-TRANSFER-FAILED)
        
        ;; Create contract record
        (map-set weather-contracts contract-id {
            contract-type: contract-type,
            weather-metric: weather-metric,
            location-id: location-id,
            strike-value: strike-value,
            premium: premium,
            notional-amount: notional-amount,
            start-block: stacks-block-height,
            expiry-block: expiry-block,
            buyer: tx-sender,
            seller: seller,
            oracle: oracle,
            settled: false,
            settlement-value: none,
            settlement-block: none,
            disputed: false,
            payout-claimed: false
        })
        
        ;; Track seller position
        (map-set seller-positions
            {contract-id: contract-id, seller: seller}
            {
                collateral-locked: required-collateral,
                collateral-ratio: COLLATERAL-RATIO,
                liquidatable: false
            }
        )
        
        ;; Track buyer premium
        (map-set buyer-premiums
            {contract-id: contract-id, buyer: tx-sender}
            {
                premium-paid: premium,
                timestamp: stacks-block-height
            }
        )
        
        ;; Update TVL
        (var-set total-value-locked (+ (var-get total-value-locked) required-collateral premium))
        
        ;; Increment nonce
        (var-set contract-nonce (+ contract-id u1))
        
        (ok contract-id)
    )
)

;; ===================================
;; Settlement Logic
;; ===================================

(define-private (calculate-payout (contract-type (string-ascii 20)) (strike uint) (settlement uint) (notional uint))
    (if (is-eq contract-type "call")
        ;; Call option: profit when settlement > strike
        (if (> settlement strike)
            (/ (* notional (- settlement strike)) strike)
            u0
        )
        ;; Put option: profit when settlement < strike
        (if (< settlement strike)
            (/ (* notional (- strike settlement)) strike)
            u0
        )
    )
)

(define-public (settle-contract (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (oracle-feed (unwrap! 
                (get-oracle-data 
                    (get oracle contract-data) 
                    (get weather-metric contract-data) 
                    (get location-id contract-data))
                ERR-STALE-ORACLE-DATA))
        )
        ;; Validation
        (asserts! (>= stacks-block-height (get expiry-block contract-data)) ERR-CONTRACT-NOT-EXPIRED)
        (asserts! (not (get settled contract-data)) ERR-ALREADY-SETTLED)
        (asserts! (is-eq tx-sender (get oracle contract-data)) ERR-UNAUTHORIZED)
        (asserts! (< (- stacks-block-height (get timestamp oracle-feed)) MAX-ORACLE-STALENESS) ERR-STALE-ORACLE-DATA)
        
        ;; Update contract with settlement
        (map-set weather-contracts contract-id
            (merge contract-data {
                settled: true,
                settlement-value: (some (get value oracle-feed)),
                settlement-block: (some stacks-block-height)
            })
        )
        
        ;; Update oracle reputation
        (let ((oracle-info (unwrap! (map-get? authorized-oracles (get oracle contract-data)) ERR-ORACLE-NOT-AUTHORIZED)))
            (map-set authorized-oracles (get oracle contract-data)
                (merge oracle-info {
                    successful-settlements: (+ (get successful-settlements oracle-info) u1)
                })
            )
        )
        
        (ok (get value oracle-feed))
    )
)

(define-public (claim-payout (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (settlement-value (unwrap! (get settlement-value contract-data) ERR-CONTRACT-NOT-EXPIRED))
            (position (unwrap! 
                (map-get? seller-positions {contract-id: contract-id, seller: (get seller contract-data)})
                ERR-POSITION-NOT-FOUND))
            (payout (calculate-payout 
                (get contract-type contract-data)
                (get strike-value contract-data)
                settlement-value
                (get notional-amount contract-data)))
            (protocol-fee-amount (/ (* (get premium contract-data) PROTOCOL-FEE) BASIS-POINTS))
            (seller-premium (- (get premium contract-data) protocol-fee-amount))
        )
        ;; Validation
        (asserts! (get settled contract-data) ERR-CONTRACT-NOT-EXPIRED)
        (asserts! (not (get payout-claimed contract-data)) ERR-ALREADY-CLAIMED)
        (asserts! (not (get disputed contract-data)) ERR-ALREADY-DISPUTED)
        
        ;; Mark as claimed
        (map-set weather-contracts contract-id
            (merge contract-data {payout-claimed: true})
        )
        
        ;; Distribute funds
        (if (> payout u0)
            (begin
                ;; Pay buyer
                (unwrap! (as-contract (stx-transfer? payout tx-sender (get buyer contract-data))) ERR-TRANSFER-FAILED)
                ;; Return remaining collateral to seller
                (let ((remaining-collateral (- (get collateral-locked position) payout)))
                    (if (> remaining-collateral u0)
                        (unwrap! (as-contract (stx-transfer? remaining-collateral tx-sender (get seller contract-data))) ERR-TRANSFER-FAILED)
                        true
                    )
                )
                ;; Pay seller premium minus protocol fee
                (unwrap! (as-contract (stx-transfer? seller-premium tx-sender (get seller contract-data))) ERR-TRANSFER-FAILED)
            )
            ;; No payout: return full collateral to seller and premium
            (begin
                (unwrap! (as-contract (stx-transfer? (get collateral-locked position) tx-sender (get seller contract-data))) ERR-TRANSFER-FAILED)
                (unwrap! (as-contract (stx-transfer? seller-premium tx-sender (get seller contract-data))) ERR-TRANSFER-FAILED)
            )
        )
        
        ;; Pay protocol fee
        (unwrap! (as-contract (stx-transfer? protocol-fee-amount tx-sender (var-get protocol-treasury))) ERR-TRANSFER-FAILED)
        
        ;; Update TVL
        (var-set total-value-locked 
            (- (var-get total-value-locked) (+ (get collateral-locked position) (get premium contract-data))))
        
        (ok payout)
    )
)

;; ===================================
;; Dispute Resolution
;; ===================================

(define-public (dispute-settlement (contract-id uint) (reason (string-ascii 200)))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (settlement-block (unwrap! (get settlement-block contract-data) ERR-CONTRACT-NOT-EXPIRED))
        )
        ;; Validation
        (asserts! (get settled contract-data) ERR-CONTRACT-NOT-EXPIRED)
        (asserts! (not (get disputed contract-data)) ERR-ALREADY-DISPUTED)
        (asserts! (not (get payout-claimed contract-data)) ERR-ALREADY-CLAIMED)
        (asserts! (< (- stacks-block-height settlement-block) ORACLE-DISPUTE-WINDOW) ERR-DISPUTE-WINDOW-CLOSED)
        (asserts! (or 
            (is-eq tx-sender (get buyer contract-data))
            (is-eq tx-sender (get seller contract-data)))
            ERR-UNAUTHORIZED)
        
        ;; Mark contract as disputed
        (map-set weather-contracts contract-id
            (merge contract-data {disputed: true})
        )
        
        ;; Create dispute record
        (map-set disputes contract-id {
            disputer: tx-sender,
            dispute-block: stacks-block-height,
            dispute-reason: reason,
            resolved: false,
            resolution-block: none
        })
        
        ;; Update oracle reputation
        (let ((oracle-info (unwrap! (map-get? authorized-oracles (get oracle contract-data)) ERR-ORACLE-NOT-AUTHORIZED)))
            (map-set authorized-oracles (get oracle contract-data)
                (merge oracle-info {
                    disputed-settlements: (+ (get disputed-settlements oracle-info) u1),
                    reputation-score: (if (> (get reputation-score oracle-info) u500)
                        (- (get reputation-score oracle-info) u500)
                        u0)
                })
            )
        )
        
        (ok true)
    )
)

(define-public (resolve-dispute (contract-id uint) (new-settlement-value uint))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (dispute-data (unwrap! (map-get? disputes contract-id) ERR-CONTRACT-NOT-FOUND))
        )
        ;; Only contract owner can resolve disputes
        (asserts! (is-contract-owner) ERR-UNAUTHORIZED)
        (asserts! (get disputed contract-data) ERR-CONTRACT-NOT-FOUND)
        (asserts! (not (get resolved dispute-data)) ERR-ALREADY-SETTLED)
        
        ;; Update settlement value
        (map-set weather-contracts contract-id
            (merge contract-data {
                settlement-value: (some new-settlement-value),
                disputed: false
            })
        )
        
        ;; Mark dispute as resolved
        (map-set disputes contract-id
            (merge dispute-data {
                resolved: true,
                resolution-block: (some stacks-block-height)
            })
        )
        
        (ok true)
    )
)

;; ===================================
;; Collateral Management
;; ===================================

(define-public (add-collateral (contract-id uint) (amount uint))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (position (unwrap! 
                (map-get? seller-positions {contract-id: contract-id, seller: tx-sender})
                ERR-POSITION-NOT-FOUND))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get seller contract-data)) ERR-UNAUTHORIZED)
        (asserts! (not (get settled contract-data)) ERR-ALREADY-SETTLED)
        (asserts! (> amount u0) ERR-INVALID-PARAMS)
        
        ;; Transfer additional collateral
        (unwrap! (stx-transfer? amount tx-sender (as-contract tx-sender)) ERR-TRANSFER-FAILED)
        
        ;; Update position
        (let ((new-collateral (+ (get collateral-locked position) amount)))
            (map-set seller-positions
                {contract-id: contract-id, seller: tx-sender}
                (merge position {
                    collateral-locked: new-collateral,
                    collateral-ratio: (/ (* new-collateral BASIS-POINTS) (get notional-amount contract-data)),
                    liquidatable: false
                })
            )
        )
        
        ;; Update TVL
        (var-set total-value-locked (+ (var-get total-value-locked) amount))
        
        (ok true)
    )
)

(define-public (liquidate-position (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? weather-contracts contract-id) ERR-CONTRACT-NOT-FOUND))
            (position (unwrap! 
                (map-get? seller-positions {contract-id: contract-id, seller: (get seller contract-data)})
                ERR-POSITION-NOT-FOUND))
            (current-ratio (get collateral-ratio position))
        )
        ;; Check if undercollateralized
        (asserts! (< current-ratio LIQUIDATION-THRESHOLD) ERR-INSUFFICIENT-COLLATERAL)
        (asserts! (not (get settled contract-data)) ERR-ALREADY-SETTLED)
        
        ;; Calculate liquidation penalty
        (let 
            (
                (penalty-amount (/ (* (get collateral-locked position) LIQUIDATION-PENALTY) BASIS-POINTS))
                (remaining-collateral (- (get collateral-locked position) penalty-amount))
            )
            ;; Pay liquidator (caller) the penalty
            (unwrap! (as-contract (stx-transfer? penalty-amount tx-sender tx-sender)) ERR-TRANSFER-FAILED)
            
            ;; Return remaining collateral to seller
            (unwrap! (as-contract (stx-transfer? remaining-collateral tx-sender (get seller contract-data))) ERR-TRANSFER-FAILED)
            
            ;; Mark position as liquidated
            (map-set seller-positions
                {contract-id: contract-id, seller: (get seller contract-data)}
                (merge position {
                    collateral-locked: u0,
                    liquidatable: true
                })
            )
            
            (ok penalty-amount)
        )
    )
)

;; ===================================
;; Read-Only Functions
;; ===================================

(define-read-only (get-contract (contract-id uint))
    (map-get? weather-contracts contract-id)
)

(define-read-only (get-position (contract-id uint) (seller principal))
    (map-get? seller-positions {contract-id: contract-id, seller: seller})
)

(define-read-only (get-oracle-info (oracle principal))
    (map-get? authorized-oracles oracle)
)

(define-read-only (get-dispute (contract-id uint))
    (map-get? disputes contract-id)
)

(define-read-only (get-total-value-locked)
    (var-get total-value-locked)
)

(define-read-only (get-protocol-stats)
    {
        total-contracts: (var-get contract-nonce),
        total-value-locked: (var-get total-value-locked),
        protocol-paused: (var-get protocol-paused),
        protocol-treasury: (var-get protocol-treasury)
    }
)

(define-read-only (calculate-potential-payout 
    (contract-type (string-ascii 20))
    (strike uint)
    (current-value uint)
    (notional uint))
    (calculate-payout contract-type strike current-value notional)
)

(define-read-only (is-contract-expired (contract-id uint))
    (match (map-get? weather-contracts contract-id)
        contract-data (>= stacks-block-height (get expiry-block contract-data))
        false
    )
)

(define-read-only (get-collateral-health (contract-id uint) (seller principal))
    (match (map-get? seller-positions {contract-id: contract-id, seller: seller})
        position (ok {
            collateral-ratio: (get collateral-ratio position),
            is-healthy: (>= (get collateral-ratio position) LIQUIDATION-THRESHOLD),
            liquidatable: (get liquidatable position)
        })
        ERR-POSITION-NOT-FOUND
    )
)