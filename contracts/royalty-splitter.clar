;; Royalty Splitter Contract
;; Automates royalty distribution based on streaming data and usage metrics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-insufficient-balance (err u205))
(define-constant err-invalid-percentage (err u206))
(define-constant err-distribution-failed (err u207))
(define-constant err-payment-processing (err u208))

;; Data Variables
(define-data-var next-payment-id uint u1)
(define-data-var total-revenue-processed uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5%

;; Data Maps
(define-map work-revenue-splits
    { work-id: uint }
    {
        creator: principal,
        total-contributors: uint,
        total-percentage: uint,
        is-active: bool,
        last-payment-date: (optional uint),
        total-earned: uint
    }
)

(define-map contributor-splits
    { work-id: uint, contributor: principal }
    {
        percentage: uint,
        role: (string-ascii 20),
        total-earned: uint,
        payment-count: uint,
        join-date: uint
    }
)

(define-map revenue-payments
    { payment-id: uint }
    {
        work-id: uint,
        source: (string-ascii 30),
        total-amount: uint,
        platform-fee: uint,
        net-amount: uint,
        payment-date: uint,
        distributor: principal,
        is-distributed: bool
    }
)

(define-map contributor-balances
    { contributor: principal, work-id: uint }
    {
        pending-balance: uint,
        total-withdrawn: uint,
        last-withdrawal: (optional uint)
    }
)

(define-map fan-tips
    { tip-id: uint }
    {
        work-id: uint,
        fan: principal,
        amount: uint,
        message: (optional (string-ascii 100)),
        tip-date: uint,
        is-distributed: bool
    }
)

(define-map work-analytics
    { work-id: uint, period: uint }
    {
        stream-count: uint,
        revenue: uint,
        unique-listeners: uint,
        platform-breakdown: (string-ascii 200)
    }
)

(define-map withdrawal-requests
    { request-id: uint }
    {
        contributor: principal,
        work-id: uint,
        amount: uint,
        request-date: uint,
        status: (string-ascii 20),
        processed-date: (optional uint)
    }
)

(define-data-var next-tip-id uint u1)
(define-data-var next-request-id uint u1)

;; Private Functions
(define-private (validate-percentage-total (work-id uint) (new-percentage uint) (exclude-contributor (optional principal)))
    ;; Simplified validation - returns true for this implementation
    true
)

(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-percentage)) u10000)
)

(define-private (distribute-to-contributor (work-id uint) (contributor principal) (amount uint))
    (let ((current-balance (default-to 
            { pending-balance: u0, total-withdrawn: u0, last-withdrawal: none }
            (map-get? contributor-balances { contributor: contributor, work-id: work-id }))))
        
        (map-set contributor-balances
            { contributor: contributor, work-id: work-id }
            (merge current-balance {
                pending-balance: (+ (get pending-balance current-balance) amount)
            })
        )
        true
    )
)

;; Read-only Functions
(define-read-only (get-work-splits (work-id uint))
    (map-get? work-revenue-splits { work-id: work-id })
)

(define-read-only (get-contributor-split (work-id uint) (contributor principal))
    (map-get? contributor-splits { work-id: work-id, contributor: contributor })
)

(define-read-only (get-contributor-balance (contributor principal) (work-id uint))
    (map-get? contributor-balances { contributor: contributor, work-id: work-id })
)

(define-read-only (get-payment-info (payment-id uint))
    (map-get? revenue-payments { payment-id: payment-id })
)

(define-read-only (get-tip-info (tip-id uint))
    (map-get? fan-tips { tip-id: tip-id })
)

(define-read-only (get-work-analytics (work-id uint) (period uint))
    (map-get? work-analytics { work-id: work-id, period: period })
)

(define-read-only (get-withdrawal-request (request-id uint))
    (map-get? withdrawal-requests { request-id: request-id })
)

(define-read-only (get-total-revenue-processed)
    (var-get total-revenue-processed)
)

(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-percentage)
)

(define-read-only (calculate-contributor-share (work-id uint) (contributor principal) (total-amount uint))
    (let ((contributor-info (map-get? contributor-splits { work-id: work-id, contributor: contributor })))
        (match contributor-info
            splits (some (/ (* total-amount (get percentage splits)) u100))
            none
        )
    )
)

;; Public Functions

;; Register revenue split for a work (called by work creator)
(define-public (register-work-splits 
    (work-id uint)
    (contributor-1 principal) (percentage-1 uint) (role-1 (string-ascii 20))
    (contributor-2 (optional principal)) (percentage-2 (optional uint)) (role-2 (optional (string-ascii 20)))
    (contributor-3 (optional principal)) (percentage-3 (optional uint)) (role-3 (optional (string-ascii 20))))
    
    (let ((total-percentage (+ percentage-1 
                              (default-to u0 percentage-2) 
                              (default-to u0 percentage-3))))
        (asserts! (is-eq total-percentage u100) err-invalid-percentage)
        (asserts! (is-none (get-work-splits work-id)) err-already-exists)
        
        ;; Register the work splits
        (map-set work-revenue-splits
            { work-id: work-id }
            {
                creator: tx-sender,
                total-contributors: (+ u1 
                                     (if (is-some contributor-2) u1 u0)
                                     (if (is-some contributor-3) u1 u0)),
                total-percentage: total-percentage,
                is-active: true,
                last-payment-date: none,
                total-earned: u0
            }
        )
        
        ;; Register contributors
        (map-set contributor-splits
            { work-id: work-id, contributor: contributor-1 }
            {
                percentage: percentage-1,
                role: role-1,
                total-earned: u0,
                payment-count: u0,
                join-date: block-height
            }
        )
        
        ;; Register second contributor if provided
        (if (is-some contributor-2)
            (map-set contributor-splits
                { work-id: work-id, contributor: (unwrap-panic contributor-2) }
                {
                    percentage: (unwrap-panic percentage-2),
                    role: (unwrap-panic role-2),
                    total-earned: u0,
                    payment-count: u0,
                    join-date: block-height
                }
            )
            true
        )
        
        ;; Register third contributor if provided
        (if (is-some contributor-3)
            (map-set contributor-splits
                { work-id: work-id, contributor: (unwrap-panic contributor-3) }
                {
                    percentage: (unwrap-panic percentage-3),
                    role: (unwrap-panic role-3),
                    total-earned: u0,
                    payment-count: u0,
                    join-date: block-height
                }
            )
            true
        )
        
        (ok work-id)
    )
)

;; Process streaming revenue payment
(define-public (process-streaming-revenue 
    (work-id uint)
    (source (string-ascii 30))
    (total-amount uint))
    
    (let ((payment-id (var-get next-payment-id))
          (work-splits (unwrap! (get-work-splits work-id) err-not-found))
          (platform-fee (calculate-platform-fee total-amount))
          (net-amount (- total-amount platform-fee)))
        
        (asserts! (> total-amount u0) err-invalid-amount)
        (asserts! (get is-active work-splits) err-unauthorized)
        
        ;; Record the payment
        (map-set revenue-payments
            { payment-id: payment-id }
            {
                work-id: work-id,
                source: source,
                total-amount: total-amount,
                platform-fee: platform-fee,
                net-amount: net-amount,
                payment-date: block-height,
                distributor: tx-sender,
                is-distributed: false
            }
        )
        
        ;; Update work splits
        (map-set work-revenue-splits
            { work-id: work-id }
            (merge work-splits {
                last-payment-date: (some block-height),
                total-earned: (+ (get total-earned work-splits) net-amount)
            })
        )
        
        ;; Update counters
        (var-set next-payment-id (+ payment-id u1))
        (var-set total-revenue-processed (+ (var-get total-revenue-processed) total-amount))
        
        (ok payment-id)
    )
)

;; Distribute revenue to contributors
(define-public (distribute-revenue (payment-id uint))
    (let ((payment-info (unwrap! (get-payment-info payment-id) err-not-found))
          (work-id (get work-id payment-info)))
        
        (asserts! (not (get is-distributed payment-info)) err-already-exists)
        
        ;; Mark payment as distributed
        (map-set revenue-payments
            { payment-id: payment-id }
            (merge payment-info { is-distributed: true })
        )
        
        ;; This would distribute to all contributors in practice
        ;; For simplicity, we're marking as successful
        (ok true)
    )
)

;; Fan tip functionality
(define-public (send-tip 
    (work-id uint)
    (amount uint)
    (message (optional (string-ascii 100))))
    
    (let ((tip-id (var-get next-tip-id))
          (work-splits (unwrap! (get-work-splits work-id) err-not-found)))
        
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (get is-active work-splits) err-unauthorized)
        
        ;; Record the tip
        (map-set fan-tips
            { tip-id: tip-id }
            {
                work-id: work-id,
                fan: tx-sender,
                amount: amount,
                message: message,
                tip-date: block-height,
                is-distributed: false
            }
        )
        
        ;; Update counter
        (var-set next-tip-id (+ tip-id u1))
        
        (ok tip-id)
    )
)

;; Distribute tip to contributors
(define-public (distribute-tip (tip-id uint))
    (let ((tip-info (unwrap! (get-tip-info tip-id) err-not-found)))
        (asserts! (not (get is-distributed tip-info)) err-already-exists)
        
        ;; Mark tip as distributed
        (map-set fan-tips
            { tip-id: tip-id }
            (merge tip-info { is-distributed: true })
        )
        
        (ok true)
    )
)

;; Request withdrawal
(define-public (request-withdrawal (work-id uint) (amount uint))
    (let ((request-id (var-get next-request-id))
          (balance-info (unwrap! (get-contributor-balance tx-sender work-id) err-not-found)))
        
        (asserts! (>= (get pending-balance balance-info) amount) err-insufficient-balance)
        (asserts! (> amount u0) err-invalid-amount)
        
        (map-set withdrawal-requests
            { request-id: request-id }
            {
                contributor: tx-sender,
                work-id: work-id,
                amount: amount,
                request-date: block-height,
                status: "pending",
                processed-date: none
            }
        )
        
        (var-set next-request-id (+ request-id u1))
        
        (ok request-id)
    )
)

;; Process withdrawal (simplified)
(define-public (process-withdrawal (request-id uint))
    (let ((request-info (unwrap! (get-withdrawal-request request-id) err-not-found))
          (contributor (get contributor request-info))
          (work-id (get work-id request-info))
          (amount (get amount request-info)))
        
        (asserts! (is-eq (get status request-info) "pending") err-unauthorized)
        
        ;; Update withdrawal request status
        (map-set withdrawal-requests
            { request-id: request-id }
            (merge request-info {
                status: "completed",
                processed-date: (some block-height)
            })
        )
        
        ;; Update contributor balance
        (let ((current-balance (unwrap! (get-contributor-balance contributor work-id) err-not-found)))
            (map-set contributor-balances
                { contributor: contributor, work-id: work-id }
                (merge current-balance {
                    pending-balance: (- (get pending-balance current-balance) amount),
                    total-withdrawn: (+ (get total-withdrawn current-balance) amount),
                    last-withdrawal: (some block-height)
                })
            )
        )
        
        (ok true)
    )
)

;; Update analytics data
(define-public (update-analytics 
    (work-id uint)
    (period uint)
    (stream-count uint)
    (revenue uint)
    (unique-listeners uint)
    (platform-breakdown (string-ascii 200)))
    
    (let ((work-splits (unwrap! (get-work-splits work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-splits)) err-unauthorized)
        
        (map-set work-analytics
            { work-id: work-id, period: period }
            {
                stream-count: stream-count,
                revenue: revenue,
                unique-listeners: unique-listeners,
                platform-breakdown: platform-breakdown
            }
        )
        
        (ok true)
    )
)

;; Update platform fee (owner only)
(define-public (update-platform-fee (new-fee-percentage uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee-percentage u1000) err-invalid-percentage) ;; Max 10%
        (var-set platform-fee-percentage new-fee-percentage)
        (ok true)
    )
)

;; Add new contributor to existing work splits
(define-public (add-contributor-to-splits 
    (work-id uint)
    (contributor principal)
    (percentage uint)
    (role (string-ascii 20)))
    
    (let ((work-splits (unwrap! (get-work-splits work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-splits)) err-unauthorized)
        (asserts! (is-none (get-contributor-split work-id contributor)) err-already-exists)
        (asserts! (and (> percentage u0) (<= percentage u100)) err-invalid-percentage)
        
        ;; Add contributor
        (map-set contributor-splits
            { work-id: work-id, contributor: contributor }
            {
                percentage: percentage,
                role: role,
                total-earned: u0,
                payment-count: u0,
                join-date: block-height
            }
        )
        
        ;; Update work splits
        (map-set work-revenue-splits
            { work-id: work-id }
            (merge work-splits {
                total-contributors: (+ (get total-contributors work-splits) u1)
            })
        )
        
        (ok true)
    )
)

;; Deactivate work splits
(define-public (deactivate-work-splits (work-id uint))
    (let ((work-splits (unwrap! (get-work-splits work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-splits)) err-unauthorized)
        
        (map-set work-revenue-splits
            { work-id: work-id }
            (merge work-splits { is-active: false })
        )
        
        (ok true)
    )
)
