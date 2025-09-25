;; Grid Services Contract
;; Manages participation in grid services like frequency regulation and peak demand reduction,
;; handles revenue sharing between storage system owners and grid service revenues,
;; coordinates with utility companies for seamless grid integration, and provides
;; real-time monitoring and control of distributed storage assets.

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u501))
(define-constant ERR-ALREADY-ENROLLED (err u502))
(define-constant ERR-NOT-ENROLLED (err u503))
(define-constant ERR-INSUFFICIENT-COMMITMENT (err u504))
(define-constant ERR-INVALID-SERVICE-TYPE (err u505))
(define-constant ERR-SERVICE-UNAVAILABLE (err u506))
(define-constant ERR-PAYMENT-FAILED (err u507))
(define-constant ERR-INVALID-PERFORMANCE (err u508))
(define-constant ERR-CONTRACT-EXPIRED (err u509))
(define-constant ERR-UTILITY-NOT-APPROVED (err u510))

;; Contract owner and administrative roles
(define-data-var contract-owner principal tx-sender)
(define-data-var revenue-pool uint u0)
(define-data-var total-participants uint u0)

;; Grid service types and rates
(define-constant FREQUENCY-REGULATION u1)
(define-constant PEAK-DEMAND-REDUCTION u2)
(define-constant VOLTAGE-SUPPORT u3)
(define-constant SPINNING-RESERVE u4)

;; Service participation data
(define-map grid-service-participants
    principal
    {
        enrolled-services: (list 10 uint),
        commitment-capacity: uint,
        performance-score: uint,
        revenue-earned: uint,
        penalties-incurred: uint,
        contract-start: uint,
        contract-duration: uint,
        utility-partner: principal
    }
)

;; Service performance tracking
(define-map service-performance
    { participant: principal, service-type: uint, period: uint }
    {
        capacity-delivered: uint,
        response-time: uint,
        availability: uint,
        earnings: uint,
        penalties: uint
    }
)

;; Utility company registrations
(define-map approved-utilities
    principal
    {
        company-name: (string-ascii 50),
        approved: bool,
        service-rates: (list 10 uint),
        payment-terms: uint,
        integration-status: (string-ascii 20)
    }
)

;; Revenue sharing pools by service type
(define-map service-revenue-pools
    uint
    {
        total-revenue: uint,
        participants-count: uint,
        distribution-rate: uint,
        last-distribution: uint
    }
)

;; Real-time monitoring data
(define-map monitoring-data
    principal
    {
        current-output: uint,
        grid-signal-response: (string-ascii 20),
        last-updated: uint,
        status: (string-ascii 20),
        control-mode: (string-ascii 20)
    }
)

;; Service availability and pricing
(define-data-var frequency-regulation-rate uint u100)
(define-data-var peak-reduction-rate uint u150)
(define-data-var voltage-support-rate uint u80)
(define-data-var spinning-reserve-rate uint u120)

;; Register utility company
(define-public (register-utility 
    (company-name (string-ascii 50)) 
    (service-rates (list 10 uint)) 
    (payment-terms uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        
        ;; Register the utility
        (map-set approved-utilities tx-sender
            {
                company-name: company-name,
                approved: true,
                service-rates: service-rates,
                payment-terms: payment-terms,
                integration-status: "active"
            }
        )
        
        (ok "Utility registered successfully")
    )
)

;; Enroll in grid services
(define-public (enroll-grid-service 
    (service-type uint) 
    (commitment-capacity uint) 
    (utility-partner principal) 
    (contract-duration uint))
    (let
        (
            (existing-participant (map-get? grid-service-participants tx-sender))
            (utility-approved (default-to false 
                (get approved (map-get? approved-utilities utility-partner))))
        )
        (asserts! utility-approved ERR-UTILITY-NOT-APPROVED)
        (asserts! (<= service-type u4) ERR-INVALID-SERVICE-TYPE)
        (asserts! (> commitment-capacity u0) ERR-INSUFFICIENT-COMMITMENT)
        
        ;; Enroll or update participant
        (match existing-participant
            participant-data
            (begin
                ;; Update existing enrollment
                (map-set grid-service-participants tx-sender
                    (merge participant-data {
                        enrolled-services: (unwrap! 
                            (as-max-len? 
                                (append (get enrolled-services participant-data) service-type) 
                                u10) 
                            ERR-INVALID-SERVICE-TYPE),
                        commitment-capacity: (+ (get commitment-capacity participant-data) commitment-capacity),
                        contract-start: stacks-block-height,
                        contract-duration: contract-duration,
                        utility-partner: utility-partner
                    })
                )
            )
            ;; New enrollment
            (begin
                (map-set grid-service-participants tx-sender
                    {
                        enrolled-services: (list service-type),
                        commitment-capacity: commitment-capacity,
                        performance-score: u100,
                        revenue-earned: u0,
                        penalties-incurred: u0,
                        contract-start: stacks-block-height,
                        contract-duration: contract-duration,
                        utility-partner: utility-partner
                    }
                )
                
                ;; Update total participants
                (var-set total-participants (+ (var-get total-participants) u1))
            )
        )
        
        ;; Initialize monitoring data
        (map-set monitoring-data tx-sender
            {
                current-output: u0,
                grid-signal-response: "ready",
                last-updated: stacks-block-height,
                status: "active",
                control-mode: "automatic"
            }
        )
        
        (ok "Successfully enrolled in grid service")
    )
)

;; Record service performance
(define-public (record-performance 
    (service-type uint) 
    (capacity-delivered uint) 
    (response-time uint) 
    (availability uint))
    (let
        (
            (participant-data (unwrap! (map-get? grid-service-participants tx-sender) ERR-NOT-ENROLLED))
            (current-period (/ stacks-block-height u144)) ;; Daily periods
            (performance-key { participant: tx-sender, service-type: service-type, period: current-period })
            (base-rate (get-service-rate service-type))
            (earnings (calculate-earnings capacity-delivered availability base-rate))
            (penalties (calculate-penalties capacity-delivered availability))
        )
        ;; Verify service enrollment
        (asserts! (is-some (index-of (get enrolled-services participant-data) service-type)) ERR-NOT-ENROLLED)
        
        ;; Record performance data
        (map-set service-performance performance-key
            {
                capacity-delivered: capacity-delivered,
                response-time: response-time,
                availability: availability,
                earnings: earnings,
                penalties: penalties
            }
        )
        
        ;; Update participant statistics
        (map-set grid-service-participants tx-sender
            (merge participant-data {
                revenue-earned: (+ (get revenue-earned participant-data) earnings),
                penalties-incurred: (+ (get penalties-incurred participant-data) penalties),
                performance-score: (calculate-performance-score availability response-time)
            })
        )
        
        (ok earnings)
    )
)

;; Update real-time monitoring data
(define-public (update-monitoring-data 
    (current-output uint) 
    (grid-signal-response (string-ascii 20)) 
    (status (string-ascii 20)))
    (let
        (
            (participant-data (unwrap! (map-get? grid-service-participants tx-sender) ERR-NOT-ENROLLED))
        )
        ;; Update monitoring information
        (map-set monitoring-data tx-sender
            {
                current-output: current-output,
                grid-signal-response: grid-signal-response,
                last-updated: stacks-block-height,
                status: status,
                control-mode: "automatic"
            }
        )
        
        (ok "Monitoring data updated")
    )
)

;; Distribute revenue to participants
(define-public (distribute-revenue (service-type uint))
    (let
        (
            (revenue-pool-data (unwrap! (map-get? service-revenue-pools service-type) ERR-SERVICE-UNAVAILABLE))
            (total-revenue (get total-revenue revenue-pool-data))
            (participants-count (get participants-count revenue-pool-data))
        )
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (asserts! (> total-revenue u0) ERR-PAYMENT-FAILED)
        
        ;; Update distribution timestamp
        (map-set service-revenue-pools service-type
            (merge revenue-pool-data {
                last-distribution: stacks-block-height
            })
        )
        
        (ok "Revenue distribution initiated")
    )
)

;; Set grid service control mode
(define-public (set-control-mode (control-mode (string-ascii 20)))
    (let
        (
            (monitoring (unwrap! (map-get? monitoring-data tx-sender) ERR-NOT-ENROLLED))
        )
        ;; Update control mode
        (map-set monitoring-data tx-sender
            (merge monitoring {
                control-mode: control-mode,
                last-updated: stacks-block-height
            })
        )
        
        (ok control-mode)
    )
)

;; Private helper functions

;; Calculate earnings based on performance
(define-private (calculate-earnings (capacity uint) (availability uint) (base-rate uint))
    (/ (* (* capacity availability) base-rate) u10000)
)

;; Calculate penalties for poor performance
(define-private (calculate-penalties (capacity uint) (availability uint))
    (if (< availability u80)
        (/ capacity u20)  ;; 5% penalty for low availability
        u0
    )
)

;; Calculate performance score
(define-private (calculate-performance-score (availability uint) (response-time uint))
    (let
        (
            (availability-score (* availability u5))
            (response-score (if (< response-time u10) u200 u100))
        )
        (/ (+ availability-score response-score) u7)
    )
)

;; Get service rate by type
(define-private (get-service-rate (service-type uint))
    (if (is-eq service-type FREQUENCY-REGULATION)
        (var-get frequency-regulation-rate)
        (if (is-eq service-type PEAK-DEMAND-REDUCTION)
            (var-get peak-reduction-rate)
            (if (is-eq service-type VOLTAGE-SUPPORT)
                (var-get voltage-support-rate)
                (var-get spinning-reserve-rate)
            )
        )
    )
)

;; Read-only functions

;; Get participant information
(define-read-only (get-participant-info (participant principal))
    (map-get? grid-service-participants participant)
)

;; Get service performance data
(define-read-only (get-service-performance (participant principal) (service-type uint) (period uint))
    (map-get? service-performance { participant: participant, service-type: service-type, period: period })
)

;; Get monitoring data
(define-read-only (get-monitoring-data (participant principal))
    (map-get? monitoring-data participant)
)

;; Get utility information
(define-read-only (get-utility-info (utility principal))
    (map-get? approved-utilities utility)
)

;; Get revenue pool information
(define-read-only (get-revenue-pool (service-type uint))
    (map-get? service-revenue-pools service-type)
)

;; Get service rates
(define-read-only (get-service-rates)
    {
        frequency-regulation: (var-get frequency-regulation-rate),
        peak-reduction: (var-get peak-reduction-rate),
        voltage-support: (var-get voltage-support-rate),
        spinning-reserve: (var-get spinning-reserve-rate)
    }
)

;; Get network statistics
(define-read-only (get-network-statistics)
    {
        total-participants: (var-get total-participants),
        revenue-pool: (var-get revenue-pool),
        active-services: u4
    }
)
