;; Lightning Network - State Channel Contract
;; Off-chain payment channels with on-chain settlement and dispute resolution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-channel-closed (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-challenge-period (err u106))
(define-constant err-invalid-signature (err u107))
(define-constant challenge-period u144) ;; ~24 hours

;; Data Variables
(define-data-var channel-counter uint u0)
(define-data-var total-locked uint u0)

;; Data Maps
(define-map channels
    uint
    {
        participant-a: principal,
        participant-b: principal,
        balance-a: uint,
        balance-b: uint,
        total-deposit: uint,
        nonce: uint,
        opened-at: uint,
        is-open: bool,
        challenge-end: (optional uint),
        final-balance-a: uint,
        final-balance-b: uint
    }
)

(define-map channel-disputes
    uint
    {
        challenger: principal,
        challenged-at: uint,
        state-nonce: uint,
        proposed-balance-a: uint,
        proposed-balance-b: uint
    }
)

(define-map participant-channels
    principal
    (list 20 uint)
)

(define-map channel-history
    {channel-id: uint, index: uint}
    {
        balance-a: uint,
        balance-b: uint,
        nonce: uint,
        updated-at: uint
    }
)

;; Read-Only Functions
(define-read-only (get-channel (channel-id uint))
    (map-get? channels channel-id)
)

(define-read-only (get-dispute (channel-id uint))
    (map-get? channel-disputes channel-id)
)

(define-read-only (get-participant-channels (participant principal))
    (default-to (list) (map-get? participant-channels participant))
)

(define-read-only (get-total-locked)
    (var-get total-locked)
)

(define-read-only (is-participant (channel-id uint) (user principal))
    (match (get-channel channel-id)
        channel (ok (or 
            (is-eq user (get participant-a channel))
            (is-eq user (get participant-b channel))
        ))
        (err err-not-found)
    )
)

;; Private Functions
(define-private (add-to-participant-channels (participant principal) (channel-id uint))
    (let ((current-list (default-to (list) (map-get? participant-channels participant))))
        (map-set participant-channels participant 
            (unwrap-panic (as-max-len? (append current-list channel-id) u20))
        )
    )
)

;; Public Functions
(define-public (open-channel (participant-b principal) (deposit-a uint) (deposit-b uint))
    (let ((channel-id (+ (var-get channel-counter) u1)))
        (asserts! (> deposit-a u0) err-invalid-amount)
        (asserts! (> deposit-b u0) err-invalid-amount)
        (asserts! (not (is-eq tx-sender participant-b)) err-unauthorized)
        
        (map-set channels channel-id {
            participant-a: tx-sender,
            participant-b: participant-b,
            balance-a: deposit-a,
            balance-b: deposit-b,
            total-deposit: (+ deposit-a deposit-b),
            nonce: u0,
            opened-at: stacks-block-height,
            is-open: true,
            challenge-end: none,
            final-balance-a: u0,
            final-balance-b: u0
        })
        
        (var-set total-locked (+ (var-get total-locked) (+ deposit-a deposit-b)))
        (add-to-participant-channels tx-sender channel-id)
        (add-to-participant-channels participant-b channel-id)
        (var-set channel-counter channel-id)
        
        (ok channel-id)
    )
)

(define-public (update-state 
    (channel-id uint) 
    (new-balance-a uint) 
    (new-balance-b uint) 
    (new-nonce uint)
)
    (let ((channel (unwrap! (get-channel channel-id) err-not-found)))
        (asserts! (get is-open channel) err-channel-closed)
        (asserts! (or 
            (is-eq tx-sender (get participant-a channel))
            (is-eq tx-sender (get participant-b channel))
        ) err-unauthorized)
        (asserts! (> new-nonce (get nonce channel)) err-invalid-amount)
        (asserts! (is-eq (+ new-balance-a new-balance-b) (get total-deposit channel)) err-invalid-amount)
        
        (map-set channels channel-id
            (merge channel {
                balance-a: new-balance-a,
                balance-b: new-balance-b,
                nonce: new-nonce
            })
        )
        
        (ok true)
    )
)

(define-public (cooperative-close (channel-id uint))
    (let ((channel (unwrap! (get-channel channel-id) err-not-found)))
        (asserts! (get is-open channel) err-channel-closed)
        (asserts! (or 
            (is-eq tx-sender (get participant-a channel))
            (is-eq tx-sender (get participant-b channel))
        ) err-unauthorized)
        
        (map-set channels channel-id
            (merge channel {
                is-open: false,
                final-balance-a: (get balance-a channel),
                final-balance-b: (get balance-b channel)
            })
        )
        
        (var-set total-locked (- (var-get total-locked) (get total-deposit channel)))
        
        (ok {
            balance-a: (get balance-a channel),
            balance-b: (get balance-b channel)
        })
    )
)

(define-public (initiate-challenge 
    (channel-id uint) 
    (proposed-balance-a uint) 
    (proposed-balance-b uint)
    (state-nonce uint)
)
    (let ((channel (unwrap! (get-channel channel-id) err-not-found)))
        (asserts! (get is-open channel) err-channel-closed)
        (asserts! (or 
            (is-eq tx-sender (get participant-a channel))
            (is-eq tx-sender (get participant-b channel))
        ) err-unauthorized)
        (asserts! (>= state-nonce (get nonce channel)) err-invalid-amount)
        (asserts! (is-eq (+ proposed-balance-a proposed-balance-b) (get total-deposit channel)) err-invalid-amount)
        
        (map-set channel-disputes channel-id {
            challenger: tx-sender,
            challenged-at: stacks-block-height,
            state-nonce: state-nonce,
            proposed-balance-a: proposed-balance-a,
            proposed-balance-b: proposed-balance-b
        })
        
        (map-set channels channel-id
            (merge channel {
                challenge-end: (some (+ stacks-block-height challenge-period))
            })
        )
        
        (ok true)
    )
)

(define-public (respond-to-challenge 
    (channel-id uint) 
    (newer-balance-a uint) 
    (newer-balance-b uint)
    (newer-nonce uint)
)
    (let (
        (channel (unwrap! (get-channel channel-id) err-not-found))
        (dispute (unwrap! (get-dispute channel-id) err-not-found))
    )
        (asserts! (get is-open channel) err-channel-closed)
        (asserts! (or 
            (is-eq tx-sender (get participant-a channel))
            (is-eq tx-sender (get participant-b channel))
        ) err-unauthorized)
        (asserts! (> newer-nonce (get state-nonce dispute)) err-invalid-amount)
        (asserts! (is-eq (+ newer-balance-a newer-balance-b) (get total-deposit channel)) err-invalid-amount)
        
        (map-set channel-disputes channel-id
            (merge dispute {
                state-nonce: newer-nonce,
                proposed-balance-a: newer-balance-a,
                proposed-balance-b: newer-balance-b
            })
        )
        
        (ok true)
    )
)

(define-public (finalize-challenge (channel-id uint))
    (let (
        (channel (unwrap! (get-channel channel-id) err-not-found))
        (dispute (unwrap! (get-dispute channel-id) err-not-found))
        (challenge-end (unwrap! (get challenge-end channel) err-not-found))
    )
        (asserts! (get is-open channel) err-channel-closed)
        (asserts! (>= stacks-block-height challenge-end) err-challenge-period)
        
        (map-set channels channel-id
            (merge channel {
                is-open: false,
                final-balance-a: (get proposed-balance-a dispute),
                final-balance-b: (get proposed-balance-b dispute),
                challenge-end: none
            })
        )
        
        (var-set total-locked (- (var-get total-locked) (get total-deposit channel)))
        
        (ok {
            balance-a: (get proposed-balance-a dispute),
            balance-b: (get proposed-balance-b dispute)
        })
    )
)

(define-public (withdraw (channel-id uint))
    (let ((channel (unwrap! (get-channel channel-id) err-not-found)))
        (asserts! (not (get is-open channel)) err-channel-closed)
        (asserts! (or 
            (is-eq tx-sender (get participant-a channel))
            (is-eq tx-sender (get participant-b channel))
        ) err-unauthorized)
        
        (let ((withdrawal-amount (if (is-eq tx-sender (get participant-a channel))
            (get final-balance-a channel)
            (get final-balance-b channel)
        )))
            (ok withdrawal-amount)
        )
    )
)

(define-public (emergency-close (channel-id uint))
    (let ((channel (unwrap! (get-channel channel-id) err-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-open channel) err-channel-closed)
        
        (map-set channels channel-id
            (merge channel {
                is-open: false,
                final-balance-a: (get balance-a channel),
                final-balance-b: (get balance-b channel)
            })
        )
        
        (var-set total-locked (- (var-get total-locked) (get total-deposit channel)))
        
        (ok true)
    )
)