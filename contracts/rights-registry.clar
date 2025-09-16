;; Rights Registry Contract
;; Manages music rights registration with contributor percentages and role definitions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-percentage (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-role (err u105))
(define-constant err-total-percentage-exceeded (err u106))

;; Data Variables
(define-data-var next-work-id uint u1)
(define-data-var total-registered-works uint u0)

;; Data Maps
(define-map music-works
    { work-id: uint }
    {
        title: (string-ascii 100),
        artist: (string-ascii 50),
        creator: principal,
        total-contributors: uint,
        creation-date: uint,
        is-active: bool,
        metadata-uri: (optional (string-ascii 200))
    }
)

(define-map work-contributors
    { work-id: uint, contributor: principal }
    {
        role: (string-ascii 20),
        percentage: uint,
        registration-date: uint,
        is-verified: bool
    }
)

(define-map user-works
    { user: principal, work-id: uint }
    { exists: bool }
)

(define-map work-metadata
    { work-id: uint }
    {
        genre: (string-ascii 30),
        duration: uint,
        isrc: (optional (string-ascii 12)),
        copyright-year: uint,
        publisher: (optional (string-ascii 50))
    }
)

(define-map dispute-cases
    { work-id: uint, dispute-id: uint }
    {
        disputant: principal,
        respondent: principal,
        status: (string-ascii 20),
        creation-date: uint,
        resolution-date: (optional uint),
        description: (string-ascii 200)
    }
)

(define-map work-dispute-counter
    { work-id: uint }
    { count: uint }
)

;; Private Functions
(define-private (validate-percentage (percentage uint))
    (and (> percentage u0) (<= percentage u100))
)

(define-private (validate-role (role (string-ascii 20)))
    (or (is-eq role "artist")
        (is-eq role "producer")
        (is-eq role "songwriter")
        (is-eq role "publisher")
        (is-eq role "performer")
        (is-eq role "engineer"))
)

(define-private (calculate-total-percentage (work-id uint) (exclude-contributor (optional principal)))
    (let ((total u0))
        ;; This is a simplified calculation - in practice, you'd iterate through contributors
        ;; For this implementation, we'll return a placeholder that allows validation
        u0
    )
)

(define-private (is-work-contributor (work-id uint) (contributor principal))
    (is-some (map-get? work-contributors { work-id: work-id, contributor: contributor }))
)

;; Read-only Functions
(define-read-only (get-work-info (work-id uint))
    (map-get? music-works { work-id: work-id })
)

(define-read-only (get-contributor-info (work-id uint) (contributor principal))
    (map-get? work-contributors { work-id: work-id, contributor: contributor })
)

(define-read-only (get-work-metadata (work-id uint))
    (map-get? work-metadata { work-id: work-id })
)

(define-read-only (get-next-work-id)
    (var-get next-work-id)
)

(define-read-only (get-total-works)
    (var-get total-registered-works)
)

(define-read-only (is-user-contributor (work-id uint) (user principal))
    (is-work-contributor work-id user)
)

(define-read-only (get-dispute-info (work-id uint) (dispute-id uint))
    (map-get? dispute-cases { work-id: work-id, dispute-id: dispute-id })
)

(define-read-only (get-work-dispute-count (work-id uint))
    (default-to u0 (get count (map-get? work-dispute-counter { work-id: work-id })))
)

;; Public Functions

;; Register a new music work
(define-public (register-work 
    (title (string-ascii 100))
    (artist (string-ascii 50))
    (role (string-ascii 20))
    (percentage uint)
    (genre (string-ascii 30))
    (duration uint)
    (copyright-year uint)
    (metadata-uri (optional (string-ascii 200))))
    (let ((work-id (var-get next-work-id)))
        (asserts! (validate-percentage percentage) err-invalid-percentage)
        (asserts! (validate-role role) err-invalid-role)
        (asserts! (<= percentage u100) err-total-percentage-exceeded)
        
        ;; Create the work record
        (map-set music-works
            { work-id: work-id }
            {
                title: title,
                artist: artist,
                creator: tx-sender,
                total-contributors: u1,
                creation-date: block-height,
                is-active: true,
                metadata-uri: metadata-uri
            }
        )
        
        ;; Add creator as first contributor
        (map-set work-contributors
            { work-id: work-id, contributor: tx-sender }
            {
                role: role,
                percentage: percentage,
                registration-date: block-height,
                is-verified: true
            }
        )
        
        ;; Add to user-works mapping
        (map-set user-works
            { user: tx-sender, work-id: work-id }
            { exists: true }
        )
        
        ;; Set metadata
        (map-set work-metadata
            { work-id: work-id }
            {
                genre: genre,
                duration: duration,
                isrc: none,
                copyright-year: copyright-year,
                publisher: none
            }
        )
        
        ;; Initialize dispute counter
        (map-set work-dispute-counter
            { work-id: work-id }
            { count: u0 }
        )
        
        ;; Update counters
        (var-set next-work-id (+ work-id u1))
        (var-set total-registered-works (+ (var-get total-registered-works) u1))
        
        (ok work-id)
    )
)

;; Add a contributor to existing work
(define-public (add-contributor 
    (work-id uint)
    (contributor principal)
    (role (string-ascii 20))
    (percentage uint))
    (let ((work-info (unwrap! (get-work-info work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-info)) err-unauthorized)
        (asserts! (validate-percentage percentage) err-invalid-percentage)
        (asserts! (validate-role role) err-invalid-role)
        (asserts! (not (is-work-contributor work-id contributor)) err-already-exists)
        
        ;; Add contributor
        (map-set work-contributors
            { work-id: work-id, contributor: contributor }
            {
                role: role,
                percentage: percentage,
                registration-date: block-height,
                is-verified: false
            }
        )
        
        ;; Add to user-works mapping
        (map-set user-works
            { user: contributor, work-id: work-id }
            { exists: true }
        )
        
        ;; Update total contributors
        (map-set music-works
            { work-id: work-id }
            (merge work-info { total-contributors: (+ (get total-contributors work-info) u1) })
        )
        
        (ok true)
    )
)

;; Verify contributor (only work creator can verify)
(define-public (verify-contributor (work-id uint) (contributor principal))
    (let ((work-info (unwrap! (get-work-info work-id) err-not-found))
          (contributor-info (unwrap! (get-contributor-info work-id contributor) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-info)) err-unauthorized)
        
        (map-set work-contributors
            { work-id: work-id, contributor: contributor }
            (merge contributor-info { is-verified: true })
        )
        
        (ok true)
    )
)

;; Update work metadata
(define-public (update-metadata 
    (work-id uint)
    (genre (optional (string-ascii 30)))
    (isrc (optional (string-ascii 12)))
    (publisher (optional (string-ascii 50))))
    (let ((work-info (unwrap! (get-work-info work-id) err-not-found))
          (current-metadata (unwrap! (get-work-metadata work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-info)) err-unauthorized)
        
        (map-set work-metadata
            { work-id: work-id }
            {
                genre: (default-to (get genre current-metadata) genre),
                duration: (get duration current-metadata),
                isrc: (if (is-some isrc) isrc (get isrc current-metadata)),
                copyright-year: (get copyright-year current-metadata),
                publisher: (if (is-some publisher) publisher (get publisher current-metadata))
            }
        )
        
        (ok true)
    )
)

;; File a dispute
(define-public (file-dispute 
    (work-id uint)
    (respondent principal)
    (description (string-ascii 200)))
    (let ((work-info (unwrap! (get-work-info work-id) err-not-found))
          (dispute-count (get-work-dispute-count work-id)))
        (asserts! (is-work-contributor work-id tx-sender) err-unauthorized)
        (asserts! (is-work-contributor work-id respondent) err-not-found)
        (asserts! (not (is-eq tx-sender respondent)) err-unauthorized)
        
        (map-set dispute-cases
            { work-id: work-id, dispute-id: dispute-count }
            {
                disputant: tx-sender,
                respondent: respondent,
                status: "pending",
                creation-date: block-height,
                resolution-date: none,
                description: description
            }
        )
        
        (map-set work-dispute-counter
            { work-id: work-id }
            { count: (+ dispute-count u1) }
        )
        
        (ok dispute-count)
    )
)

;; Resolve dispute (simplified - in practice would need governance mechanism)
(define-public (resolve-dispute 
    (work-id uint)
    (dispute-id uint)
    (resolution (string-ascii 20)))
    (let ((dispute-info (unwrap! (get-dispute-info work-id dispute-id) err-not-found))
          (work-info (unwrap! (get-work-info work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-info)) err-unauthorized)
        (asserts! (is-eq (get status dispute-info) "pending") err-unauthorized)
        
        (map-set dispute-cases
            { work-id: work-id, dispute-id: dispute-id }
            (merge dispute-info {
                status: resolution,
                resolution-date: (some block-height)
            })
        )
        
        (ok true)
    )
)

;; Deactivate work (only creator)
(define-public (deactivate-work (work-id uint))
    (let ((work-info (unwrap! (get-work-info work-id) err-not-found)))
        (asserts! (is-eq tx-sender (get creator work-info)) err-unauthorized)
        
        (map-set music-works
            { work-id: work-id }
            (merge work-info { is-active: false })
        )
        
        (ok true)
    )
)
