;; Cognitive Contribution Oracle Contract
;; Brain activity monitoring and AI model integration for cognitive contribution measurement
;; This contract serves as the primary interface for capturing and validating cognitive contributions

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-DATA (err u101))
(define-constant ERR-CONTRIBUTION-EXISTS (err u102))
(define-constant ERR-CONTRIBUTION-NOT-FOUND (err u103))
(define-constant ERR-INSUFFICIENT-THRESHOLD (err u104))
(define-constant ERR-ORACLE-OFFLINE (err u105))
(define-constant ERR-VALIDATION-FAILED (err u106))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-CONTRIBUTION-SCORE u50)
(define-constant MAX-NEURAL-DATA-SIZE u1000)
(define-constant VALIDATION-THRESHOLD u75)
(define-constant ORACLE-ACTIVE-PERIOD u144) ;; ~24 hours in blocks

;; Data structures for cognitive contributions
(define-map cognitive-contributions
    { contributor: principal, contribution-id: uint }
    {
        neural-data-hash: (buff 32),
        ai-model-feedback: uint,
        contribution-score: uint,
        validation-status: (string-ascii 20),
        timestamp: uint,
        block-height: uint,
        amplification-factor: uint
    }
)

;; Oracle status and configuration
(define-map oracle-status
    { oracle-id: uint }
    {
        is-active: bool,
        last-heartbeat: uint,
        validation-count: uint,
        accuracy-score: uint,
        operator: principal
    }
)

;; AI model integration metrics
(define-map model-metrics
    { model-id: (string-ascii 50) }
    {
        total-contributions: uint,
        average-improvement: uint,
        last-update: uint,
        status: (string-ascii 20)
    }
)

;; Contributor profiles
(define-map contributor-profiles
    { contributor: principal }
    {
        total-contributions: uint,
        average-score: uint,
        reputation-level: uint,
        last-contribution: uint,
        total-amplification: uint
    }
)

;; Global state variables
(define-data-var next-contribution-id uint u1)
(define-data-var next-oracle-id uint u1)
(define-data-var total-contributions uint u0)
(define-data-var system-health-score uint u100)
(define-data-var oracle-consensus-threshold uint u3)

;; Authorization functions
(define-private (is-contract-owner (caller principal))
    (is-eq caller CONTRACT-OWNER)
)

(define-private (is-authorized-oracle (oracle-id uint))
    (match (map-get? oracle-status { oracle-id: oracle-id })
        oracle-data (get is-active oracle-data)
        false
    )
)

;; Neural data validation functions
(define-private (validate-neural-data (data-hash (buff 32)) (size uint))
    (and 
        (> size u0)
        (< size MAX-NEURAL-DATA-SIZE)
        (> (len data-hash) u0)
    )
)

(define-private (calculate-contribution-score (neural-data-hash (buff 32)) (ai-feedback uint))
    (let (
        (base-score (+ ai-feedback u10))
        (complexity-bonus (if (> (len neural-data-hash) u20) u15 u5))
        (final-score (+ base-score complexity-bonus))
    )
        (if (> final-score u100) u100 final-score)
    )
)

(define-private (calculate-amplification-factor (score uint) (reputation uint))
    (let (
        (base-factor u100)
        (score-multiplier (/ (* score u50) u100))
        (reputation-bonus (/ (* reputation u25) u100))
    )
        (+ base-factor score-multiplier reputation-bonus)
    )
)

;; Public functions for submitting cognitive contributions
(define-public (submit-cognitive-contribution 
    (neural-data-hash (buff 32))
    (ai-model-feedback uint)
    (data-size uint)
    )
    (let (
        (contribution-id (var-get next-contribution-id))
        (contributor tx-sender)
        (current-block stacks-block-height)
        (contribution-score (calculate-contribution-score neural-data-hash ai-model-feedback))
    )
        ;; Validate input data
        (asserts! (validate-neural-data neural-data-hash data-size) ERR-INVALID-DATA)
        (asserts! (>= contribution-score MIN-CONTRIBUTION-SCORE) ERR-INSUFFICIENT-THRESHOLD)
        
        ;; Check if contribution already exists
        (asserts! (is-none (map-get? cognitive-contributions 
            { contributor: contributor, contribution-id: contribution-id })) 
            ERR-CONTRIBUTION-EXISTS)
        
        ;; Get contributor profile or create default
        (let (
            (profile (default-to 
                { total-contributions: u0, average-score: u0, reputation-level: u1, 
                  last-contribution: u0, total-amplification: u0 }
                (map-get? contributor-profiles { contributor: contributor })
            ))
            (amplification (calculate-amplification-factor 
                contribution-score (get reputation-level profile)))
        )
            ;; Store the contribution
            (map-set cognitive-contributions
                { contributor: contributor, contribution-id: contribution-id }
                {
                    neural-data-hash: neural-data-hash,
                    ai-model-feedback: ai-model-feedback,
                    contribution-score: contribution-score,
                    validation-status: "pending",
                    timestamp: current-block,
                    block-height: current-block,
                    amplification-factor: amplification
                }
            )
            
            ;; Update contributor profile
            (map-set contributor-profiles
                { contributor: contributor }
                {
                    total-contributions: (+ (get total-contributions profile) u1),
                    average-score: (/ (+ (* (get average-score profile) (get total-contributions profile)) 
                                         contribution-score) 
                                     (+ (get total-contributions profile) u1)),
                    reputation-level: (if (> (get total-contributions profile) u10) 
                                         (+ (get reputation-level profile) u1) 
                                         (get reputation-level profile)),
                    last-contribution: current-block,
                    total-amplification: (+ (get total-amplification profile) amplification)
                }
            )
            
            ;; Update global counters
            (var-set next-contribution-id (+ contribution-id u1))
            (var-set total-contributions (+ (var-get total-contributions) u1))
            
            (ok contribution-id)
        )
    )
)

;; Oracle validation functions
(define-public (validate-contribution 
    (contributor principal)
    (contribution-id uint)
    (oracle-id uint)
    (validation-result bool)
    )
    (let (
        (oracle-data (unwrap! (map-get? oracle-status { oracle-id: oracle-id }) ERR-NOT-AUTHORIZED))
        (contribution-data (unwrap! (map-get? cognitive-contributions 
            { contributor: contributor, contribution-id: contribution-id }) ERR-CONTRIBUTION-NOT-FOUND))
    )
        ;; Verify oracle is active and authorized
        (asserts! (get is-active oracle-data) ERR-ORACLE-OFFLINE)
        (asserts! (is-eq tx-sender (get operator oracle-data)) ERR-NOT-AUTHORIZED)
        
        ;; Update validation status
        (map-set cognitive-contributions
            { contributor: contributor, contribution-id: contribution-id }
            (merge contribution-data {
                validation-status: (if validation-result "validated" "rejected")
            })
        )
        
        ;; Update oracle metrics
        (map-set oracle-status
            { oracle-id: oracle-id }
            (merge oracle-data {
                validation-count: (+ (get validation-count oracle-data) u1),
                last-heartbeat: stacks-block-height
            })
        )
        
        (ok validation-result)
    )
)

;; AI model integration functions
(define-public (update-model-metrics 
    (model-id (string-ascii 50))
    (improvement-score uint)
    )
    (let (
        (current-metrics (default-to 
            { total-contributions: u0, average-improvement: u0, 
              last-update: u0, status: "active" }
            (map-get? model-metrics { model-id: model-id })
        ))
    )
        (map-set model-metrics
            { model-id: model-id }
            {
                total-contributions: (+ (get total-contributions current-metrics) u1),
                average-improvement: (/ (+ (* (get average-improvement current-metrics) 
                                             (get total-contributions current-metrics))
                                          improvement-score)
                                       (+ (get total-contributions current-metrics) u1)),
                last-update: stacks-block-height,
                status: "active"
            }
        )
        
        (ok true)
    )
)

;; Oracle management functions (owner only)
(define-public (register-oracle (operator principal))
    (let (
        (oracle-id (var-get next-oracle-id))
    )
        (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
        
        (map-set oracle-status
            { oracle-id: oracle-id }
            {
                is-active: true,
                last-heartbeat: stacks-block-height,
                validation-count: u0,
                accuracy-score: u100,
                operator: operator
            }
        )
        
        (var-set next-oracle-id (+ oracle-id u1))
        (ok oracle-id)
    )
)

;; Read-only functions for querying data
(define-read-only (get-contribution-details (contributor principal) (contribution-id uint))
    (map-get? cognitive-contributions { contributor: contributor, contribution-id: contribution-id })
)

(define-read-only (get-contributor-profile (contributor principal))
    (map-get? contributor-profiles { contributor: contributor })
)

(define-read-only (get-oracle-status (oracle-id uint))
    (map-get? oracle-status { oracle-id: oracle-id })
)

(define-read-only (get-model-metrics (model-id (string-ascii 50)))
    (map-get? model-metrics { model-id: model-id })
)

(define-read-only (get-system-stats)
    {
        total-contributions: (var-get total-contributions),
        next-contribution-id: (var-get next-contribution-id),
        system-health: (var-get system-health-score),
        oracle-threshold: (var-get oracle-consensus-threshold)
    }
)

;; System health monitoring
(define-public (update-system-health)
    (let (
        (total-contribs (var-get total-contributions))
        (health-score (if (> total-contribs u100) 
                         (if (> (+ u50 (/ total-contribs u10)) u100) u100 (+ u50 (/ total-contribs u10)))
                         (if (< (/ total-contribs u2) u1) u1 (/ total-contribs u2))))
    )
        (var-set system-health-score health-score)
        (ok health-score)
    )
)
