;; Kommit Smart Contract
;; Forge your STX into commitment bonds and earn Forge Tokens
;; Redeem your bonds once the forging period completes

;; Constants
(define-constant MASTER_FORGER tx-sender)
(define-constant ERR_ACCESS_DENIED (err u400))
(define-constant ERR_FUNDS_INSUFFICIENT (err u401))
(define-constant ERR_BOND_NOT_FOUND (err u402))
(define-constant ERR_BOND_LOCKED (err u403))
(define-constant ERR_AMOUNT_INVALID (err u404))
(define-constant ERR_PERIOD_TOO_SHORT (err u405))
(define-constant ERR_BOND_REDEEMED (err u406))

;; Minimum forging period in blocks (approximately 1 day = 144 blocks)
(define-constant MIN_FORGE_PERIOD u144)

;; Forge token implementation
(define-fungible-token forge-token)

;; Contract Variables
(define-data-var forge-token-label (string-ascii 32) "StakeForge Token")
(define-data-var forge-token-symbol (string-ascii 10) "SFT")
(define-data-var forge-decimals uint u6)
(define-data-var forge-supply uint u0)
(define-data-var bond-index uint u0)

;; Contract Maps
(define-map commitment-bonds
  { staker: principal, bond-id: uint }
  {
    staked-value: uint,
    forged-at: uint,
    matures-at: uint,
    is-redeemed: bool
  }
)

(define-map staker-bonds
  { staker: principal }
  { bond-list: (list 100 uint) }
)

;; Readonly functions
(define-read-only (get-forge-token-label)
  (ok (var-get forge-token-label))
)

(define-read-only (get-forge-token-symbol)
  (ok (var-get forge-token-symbol))
)

(define-read-only (get-forge-decimals)
  (ok (var-get forge-decimals))
)

(define-read-only (get-forge-supply)
  (ok (ft-get-supply forge-token))
)

(define-read-only (get-forge-balance (holder principal))
  (ok (ft-get-balance forge-token holder))
)

(define-read-only (get-bond-details (staker principal) (bond-id uint))
  (map-get? commitment-bonds { staker: staker, bond-id: bond-id })
)

(define-read-only (get-staker-bonds (staker principal))
  (default-to 
    { bond-list: (list) }
    (map-get? staker-bonds { staker: staker })
  )
)

(define-read-only (get-chain-height)
  (ok stacks-block-height)
)

(define-read-only (is-bond-mature (staker principal) (bond-id uint))
  (match (map-get? commitment-bonds { staker: staker, bond-id: bond-id })
    bond-info
    (and 
      (>= stacks-block-height (get matures-at bond-info))
      (not (get is-redeemed bond-info))
    )
    false
  )
)

(define-read-only (get-bond-index)
  (var-get bond-index)
)

;; Private helper functions
(define-private (append-bond-to-staker (staker principal) (bond-id uint))
  (let ((existing-bonds (get bond-list (get-staker-bonds staker))))
    (match (as-max-len? (append existing-bonds bond-id) u100)
      updated-bonds (map-set staker-bonds
                      { staker: staker }
                      { bond-list: updated-bonds })
      (map-set staker-bonds
        { staker: staker }
        { bond-list: existing-bonds })
    )
  )
)

;; Public transaction functions
(define-public (transmit-tokens (token-amount uint) (source principal) (target principal) (memo-data (optional (buff 34))))
  (begin
    (asserts! (or (is-eq source tx-sender) (is-eq source MASTER_FORGER)) ERR_ACCESS_DENIED)
    (ft-transfer? forge-token token-amount source target)
  )
)

(define-public (forge-commitment (stake-amount uint) (forge-duration uint))
  (let (
    (bond-id (+ (var-get bond-index) u1))
    (matures-at (+ stacks-block-height forge-duration))
    (staker tx-sender)
  )
    ;; Validate inputs
    (asserts! (> stake-amount u0) ERR_AMOUNT_INVALID)
    (asserts! (>= forge-duration MIN_FORGE_PERIOD) ERR_PERIOD_TOO_SHORT)
    (asserts! (>= (stx-get-balance staker) stake-amount) ERR_FUNDS_INSUFFICIENT)
    
    ;; Transfer STX into forge
    (try! (stx-transfer? stake-amount staker (as-contract tx-sender)))
    
    ;; Mint forge tokens to staker
    (try! (ft-mint? forge-token stake-amount staker))
    
    ;; Create commitment bond
    (map-set commitment-bonds
      { staker: staker, bond-id: bond-id }
      {
        staked-value: stake-amount,
        forged-at: stacks-block-height,
        matures-at: matures-at,
        is-redeemed: false
      }
    )
    
    ;; Register bond with staker
    (append-bond-to-staker staker bond-id)
    
    ;; Update bond index
    (var-set bond-index bond-id)
    
    (ok { bond-id: bond-id, matures-at: matures-at })
  )
)

(define-public (redeem-commitment (bond-id uint))
  (let (
    (staker tx-sender)
    (bond-identifier { staker: staker, bond-id: bond-id })
  )
    (match (map-get? commitment-bonds bond-identifier)
      bond-info
      (begin
        ;; Validate redemption
        (asserts! (not (get is-redeemed bond-info)) ERR_BOND_REDEEMED)
        (asserts! (>= stacks-block-height (get matures-at bond-info)) ERR_BOND_LOCKED)
        (asserts! (>= (ft-get-balance forge-token staker) (get staked-value bond-info)) ERR_FUNDS_INSUFFICIENT)
        
        ;; Burn forge tokens
        (try! (ft-burn? forge-token (get staked-value bond-info) staker))
        
        ;; Return STX to staker
        (try! (as-contract (stx-transfer? (get staked-value bond-info) tx-sender staker)))
        
        ;; Mark bond as redeemed
        (map-set commitment-bonds
          bond-identifier
          (merge bond-info { is-redeemed: true })
        )
        
        (ok (get staked-value bond-info))
      )
      ERR_BOND_NOT_FOUND
    )
  )
)

(define-public (master-redeem (staker principal) (bond-id uint))
  (let (
    (bond-identifier { staker: staker, bond-id: bond-id })
  )
    ;; Master forger exclusive access
    (asserts! (is-eq tx-sender MASTER_FORGER) ERR_ACCESS_DENIED)
    
    (match (map-get? commitment-bonds bond-identifier)
      bond-info
      (begin
        ;; Validate redemption eligibility
        (asserts! (not (get is-redeemed bond-info)) ERR_BOND_REDEEMED)
        (asserts! (>= (ft-get-balance forge-token staker) (get staked-value bond-info)) ERR_FUNDS_INSUFFICIENT)
        
        ;; Burn forge tokens from staker
        (try! (ft-burn? forge-token (get staked-value bond-info) staker))
        
        ;; Transfer STX back to staker
        (try! (as-contract (stx-transfer? (get staked-value bond-info) tx-sender staker)))
        
        ;; Update bond status
        (map-set commitment-bonds
          bond-identifier
          (merge bond-info { is-redeemed: true })
        )
        
        (ok (get staked-value bond-info))
      )
      ERR_BOND_NOT_FOUND
    )
  )
)

;; Initialize forge
(print "StakeForge contract is live and ready for forging")