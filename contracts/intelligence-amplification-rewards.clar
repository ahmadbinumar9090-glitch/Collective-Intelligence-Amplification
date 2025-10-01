;; Intelligence Amplification Rewards Contract
;; Automated rewards for cognitive contributions that enhance collective intelligence outcomes
;; This contract manages the calculation and distribution of merit-based rewards

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INSUFFICIENT-BALANCE (err u201))
(define-constant ERR-REWARD-NOT-FOUND (err u202))
(define-constant ERR-REWARD-ALREADY-CLAIMED (err u203))
(define-constant ERR-INVALID-AMOUNT (err u204))
(define-constant ERR-CONTRACT-PAUSED (err u205))
(define-constant ERR-MINIMUM-THRESHOLD (err u206))
(define-constant ERR-COOLDOWN-ACTIVE (err u207))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant REWARD-PRECISION u1000000) ;; 6 decimal precision
(define-constant BASE-REWARD-AMOUNT u1000000) ;; 1 STX in micro-STX
(define-constant MIN-CONTRIBUTION-SCORE u60)
(define-constant MAX-REWARD-MULTIPLIER u500) ;; 5x maximum multiplier
(define-constant COLLECTIVE-BONUS-THRESHOLD u10)
(define-constant REWARD-COOLDOWN-BLOCKS u144) ;; ~24 hours
(define-constant TREASURY-RESERVE-RATIO u20) ;; 20% reserve

;; Token definition for Intelligence Amplification Token (IAT)
(define-fungible-token intelligence-amplification-token)

;; Reward distribution maps
(define-map reward-pools
    { pool-id: uint }
    {
        total-allocated: uint,
        distributed: uint,
        active: bool,
        pool-type: (string-ascii 20),
        creation-block: uint,
        expiry-block: uint
    }
)

;; Individual reward records
(define-map contributor-rewards
    { contributor: principal, reward-id: uint }
    {
        amount: uint,
        contribution-id: uint,
        reward-type: (string-ascii 30),
        multiplier: uint,
        claimed: bool,
        claim-deadline: uint,
        created-at: uint
    }
)

;; Contribution scoring and metrics
(define-map contribution-scores
    { contribution-id: uint }
    {
        base-score: uint,
        amplification-score: uint,
        collective-impact: uint,
        ai-improvement-metric: uint,
        final-reward-score: uint
    }
)

;; Reward distribution history
(define-map reward-history
    { block-height: uint }
    {
        total-rewards-distributed: uint,
        unique-contributors: uint,
        average-reward: uint,
        collective-bonus-triggered: bool
    }
)

;; Contributor performance tracking
(define-map contributor-performance
    { contributor: principal }
    {
        total-rewards-earned: uint,
        total-contributions-rewarded: uint,
        average-contribution-score: uint,
        performance-tier: uint,
        last-reward-claim: uint,
        consecutive-contributions: uint
    }
)

;; Global state variables
(define-data-var next-reward-id uint u1)
(define-data-var next-pool-id uint u1)
(define-data-var total-rewards-distributed uint u0)
(define-data-var contract-paused bool false)
(define-data-var treasury-balance uint u0)
(define-data-var global-multiplier uint u100) ;; Base 100%
(define-data-var collective-intelligence-score uint u0)

;; Authorization and access control
(define-private (is-contract-owner (caller principal))
    (is-eq caller CONTRACT-OWNER)
)

(define-private (contract-is-active)
    (not (var-get contract-paused))
)

;; Reward calculation functions
(define-private (calculate-base-reward (contribution-score uint))
    (let (
        (score-ratio (/ (* contribution-score REWARD-PRECISION) u100))
        (base-amount (/ (* BASE-REWARD-AMOUNT score-ratio) REWARD-PRECISION))
    )
        (if (> base-amount u0) base-amount u1)
    )
)

(define-private (calculate-performance-multiplier (contributor principal))
    (let (
        (performance (default-to 
            { total-rewards-earned: u0, total-contributions-rewarded: u0, 
              average-contribution-score: u0, performance-tier: u1, 
              last-reward-claim: u0, consecutive-contributions: u0 }
            (map-get? contributor-performance { contributor: contributor })
        ))
        (tier (get performance-tier performance))
        (consecutive (get consecutive-contributions performance))
    )
        (+ u100 ;; Base 100%
           (* tier u10) ;; 10% per tier
           (if (> (* consecutive u5) u50) u50 (* consecutive u5))) ;; 5% per consecutive, max 50%
    )
)

(define-private (calculate-collective-bonus (total-participants uint))
    (if (>= total-participants COLLECTIVE-BONUS-THRESHOLD)
        (+ u100 (if (> (* (- total-participants COLLECTIVE-BONUS-THRESHOLD) u5) u100) u100 (* (- total-participants COLLECTIVE-BONUS-THRESHOLD) u5)))
        u100
    )
)

(define-private (calculate-final-reward 
    (base-reward uint)
    (performance-multiplier uint)
    (collective-bonus uint)
    (global-mult uint)
    )
    (let (
        (intermediate (* base-reward (/ performance-multiplier u100)))
        (with-collective (* intermediate (/ collective-bonus u100)))
        (final-amount (* with-collective (/ global-mult u100)))
    )
        (if (> final-amount (* BASE-REWARD-AMOUNT MAX-REWARD-MULTIPLIER u100)) 
            (* BASE-REWARD-AMOUNT MAX-REWARD-MULTIPLIER u100) 
            final-amount)
    )
)

;; Reward creation and distribution functions
(define-public (create-reward-pool 
    (total-allocation uint)
    (pool-type (string-ascii 20))
    (duration-blocks uint)
    )
    (let (
        (pool-id (var-get next-pool-id))
        (expiry (+ stacks-block-height duration-blocks))
    )
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (> total-allocation u0) ERR-INVALID-AMOUNT)
        (asserts! (contract-is-active) ERR-CONTRACT-PAUSED)
        
        ;; Create the reward pool
        (map-set reward-pools
            { pool-id: pool-id }
            {
                total-allocated: total-allocation,
                distributed: u0,
                active: true,
                pool-type: pool-type,
                creation-block: stacks-block-height,
                expiry-block: expiry
            }
        )
        
        ;; Mint tokens for the pool
        (try! (ft-mint? intelligence-amplification-token total-allocation tx-sender))
        
        ;; Update state
        (var-set next-pool-id (+ pool-id u1))
        (var-set treasury-balance (+ (var-get treasury-balance) total-allocation))
        
        (ok pool-id)
    )
)

(define-public (calculate-and-create-reward 
    (contributor principal)
    (contribution-id uint)
    (contribution-score uint)
    (amplification-factor uint)
    )
    (let (
        (reward-id (var-get next-reward-id))
        (base-reward (calculate-base-reward contribution-score))
        (performance-mult (calculate-performance-multiplier contributor))
        (collective-bonus u100) ;; Calculate dynamically in production
        (global-mult (var-get global-multiplier))
        (final-reward (calculate-final-reward base-reward performance-mult collective-bonus global-mult))
        (claim-deadline (+ stacks-block-height u1008)) ;; ~1 week to claim
    )
        (asserts! (contract-is-active) ERR-CONTRACT-PAUSED)
        (asserts! (>= contribution-score MIN-CONTRIBUTION-SCORE) ERR-MINIMUM-THRESHOLD)
        (asserts! (> final-reward u0) ERR-INVALID-AMOUNT)
        
        ;; Check cooldown period
        (let (
            (performance (map-get? contributor-performance { contributor: contributor }))
            (last-claim (match performance 
                perf-data (get last-reward-claim perf-data) 
                u0))
        )
            (asserts! 
                (or (is-eq last-claim u0) (>= (- stacks-block-height last-claim) REWARD-COOLDOWN-BLOCKS))
                ERR-COOLDOWN-ACTIVE
            )
        )
        
        ;; Store contribution scoring details
        (map-set contribution-scores
            { contribution-id: contribution-id }
            {
                base-score: contribution-score,
                amplification-score: amplification-factor,
                collective-impact: collective-bonus,
                ai-improvement-metric: u85, ;; Placeholder - integrate with oracle
                final-reward-score: (/ final-reward BASE-REWARD-AMOUNT)
            }
        )
        
        ;; Create reward record
        (map-set contributor-rewards
            { contributor: contributor, reward-id: reward-id }
            {
                amount: final-reward,
                contribution-id: contribution-id,
                reward-type: "cognitive-contribution",
                multiplier: performance-mult,
                claimed: false,
                claim-deadline: claim-deadline,
                created-at: stacks-block-height
            }
        )
        
        ;; Update global state
        (var-set next-reward-id (+ reward-id u1))
        
        (ok reward-id)
    )
)

(define-public (claim-reward (reward-id uint))
    (let (
        (reward-data (unwrap! (map-get? contributor-rewards 
            { contributor: tx-sender, reward-id: reward-id }) ERR-REWARD-NOT-FOUND))
        (reward-amount (get amount reward-data))
    )
        (asserts! (contract-is-active) ERR-CONTRACT-PAUSED)
        (asserts! (not (get claimed reward-data)) ERR-REWARD-ALREADY-CLAIMED)
        (asserts! (<= stacks-block-height (get claim-deadline reward-data)) ERR-REWARD-NOT-FOUND)
        (asserts! (>= (var-get treasury-balance) reward-amount) ERR-INSUFFICIENT-BALANCE)
        
        ;; Transfer reward tokens
        (try! (ft-transfer? intelligence-amplification-token reward-amount tx-sender tx-sender))
        
        ;; Mark as claimed
        (map-set contributor-rewards
            { contributor: tx-sender, reward-id: reward-id }
            (merge reward-data { claimed: true })
        )
        
        ;; Update contributor performance
        (let (
            (performance (default-to 
                { total-rewards-earned: u0, total-contributions-rewarded: u0, 
                  average-contribution-score: u0, performance-tier: u1, 
                  last-reward-claim: u0, consecutive-contributions: u0 }
                (map-get? contributor-performance { contributor: tx-sender })
            ))
        )
            (map-set contributor-performance
                { contributor: tx-sender }
                {
                    total-rewards-earned: (+ (get total-rewards-earned performance) reward-amount),
                    total-contributions-rewarded: (+ (get total-contributions-rewarded performance) u1),
                    average-contribution-score: (/ (+ (* (get average-contribution-score performance) 
                                                         (get total-contributions-rewarded performance))
                                                      (get base-score (unwrap-panic 
                                                        (map-get? contribution-scores 
                                                          { contribution-id: (get contribution-id reward-data) }))))
                                                   (+ (get total-contributions-rewarded performance) u1)),
                    performance-tier: (if (> (get total-contributions-rewarded performance) u20) 
                                         (if (> (+ (get performance-tier performance) u1) u10) u10 (+ (get performance-tier performance) u1))
                                         (get performance-tier performance)),
                    last-reward-claim: stacks-block-height,
                    consecutive-contributions: (+ (get consecutive-contributions performance) u1)
                }
            )
        )
        
        ;; Update global statistics
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
        (var-set treasury-balance (- (var-get treasury-balance) reward-amount))
        
        (ok reward-amount)
    )
)

;; Administrative functions
(define-public (pause-contract)
    (begin
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

(define-public (unpause-contract)
    (begin
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        (var-set contract-paused false)
        (ok true)
    )
)

(define-public (update-global-multiplier (new-multiplier uint))
    (begin
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (and (>= new-multiplier u50) (<= new-multiplier u200)) ERR-INVALID-AMOUNT)
        (var-set global-multiplier new-multiplier)
        (ok new-multiplier)
    )
)

;; Read-only functions
(define-read-only (get-reward-details (contributor principal) (reward-id uint))
    (map-get? contributor-rewards { contributor: contributor, reward-id: reward-id })
)

(define-read-only (get-contributor-performance (contributor principal))
    (map-get? contributor-performance { contributor: contributor })
)

(define-read-only (get-contribution-score (contribution-id uint))
    (map-get? contribution-scores { contribution-id: contribution-id })
)

(define-read-only (get-reward-pool-info (pool-id uint))
    (map-get? reward-pools { pool-id: pool-id })
)

(define-read-only (get-contract-stats)
    {
        total-rewards-distributed: (var-get total-rewards-distributed),
        treasury-balance: (var-get treasury-balance),
        contract-paused: (var-get contract-paused),
        global-multiplier: (var-get global-multiplier),
        next-reward-id: (var-get next-reward-id),
        collective-intelligence-score: (var-get collective-intelligence-score)
    }
)

(define-read-only (get-token-balance (account principal))
    (ft-get-balance intelligence-amplification-token account)
)

;; Token utility functions
(define-read-only (get-token-supply)
    (ft-get-supply intelligence-amplification-token)
)

(define-public (transfer-tokens (amount uint) (recipient principal))
    (ft-transfer? intelligence-amplification-token amount tx-sender recipient)
)

;; Emergency functions
(define-public (emergency-withdraw (amount uint))
    (begin
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (var-get contract-paused) ERR-CONTRACT-PAUSED)
        (try! (stx-transfer? amount tx-sender CONTRACT-OWNER))
        (ok amount)
    )
)
