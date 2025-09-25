;; Storage Coordination Contract
;; Coordinates distributed battery systems for optimal charging and discharging
;; based on grid conditions, manages demand response programs, handles emergency
;; backup power distribution, and provides predictive algorithms for renewable energy storage

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-ALREADY-EXISTS (err u402))
(define-constant ERR-NOT-FOUND (err u403))
(define-constant ERR-INVALID-CAPACITY (err u404))
(define-constant ERR-INVALID-CHARGE-LEVEL (err u405))
(define-constant ERR-SYSTEM-OFFLINE (err u406))
(define-constant ERR-INSUFFICIENT-POWER (err u407))
(define-constant ERR-EMERGENCY-ACTIVE (err u408))
(define-constant ERR-INVALID-SCHEDULE (err u409))
(define-constant ERR-MAINTENANCE-MODE (err u410))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; System status
(define-data-var emergency-active bool false)
(define-data-var total-network-capacity uint u0)
(define-data-var active-systems-count uint u0)

;; Storage system data structure
(define-map storage-systems
    principal
    {
        capacity: uint,
        current-charge: uint,
        location: (string-ascii 50),
        status: (string-ascii 20),
        last-updated: uint,
        efficiency-rating: uint,
        is-active: bool,
        emergency-priority: uint
    }
)

;; Charging schedules for optimization
(define-map charging-schedules
    principal
    {
        start-time: uint,
        end-time: uint,
        target-charge: uint,
        priority: uint,
        grid-signal: (string-ascii 20)
    }
)

;; Demand response participation
(define-map demand-response-participants
    principal
    {
        enrolled: bool,
        commitment-level: uint,
        response-history: uint,
        last-participation: uint,
        rewards-earned: uint
    }
)

;; Emergency backup allocations
(define-map emergency-allocations
    principal
    {
        allocated-power: uint,
        critical-load: bool,
        backup-duration: uint,
        activation-time: uint
    }
)

;; Grid condition data
(define-data-var grid-demand uint u100)
(define-data-var renewable-forecast uint u50)
(define-data-var peak-hours bool false)

;; Register a new storage system
(define-public (register-storage-system 
    (capacity uint) 
    (location (string-ascii 50)) 
    (efficiency-rating uint))
    (let
        (
            (system-exists (is-some (map-get? storage-systems tx-sender)))
        )
        (asserts! (not system-exists) ERR-ALREADY-EXISTS)
        (asserts! (> capacity u0) ERR-INVALID-CAPACITY)
        (asserts! (<= efficiency-rating u100) ERR-INVALID-CAPACITY)
        
        ;; Register the storage system
        (map-set storage-systems tx-sender
            {
                capacity: capacity,
                current-charge: u0,
                location: location,
                status: "online",
                last-updated: stacks-block-height,
                efficiency-rating: efficiency-rating,
                is-active: true,
                emergency-priority: u5
            }
        )
        
        ;; Update network statistics
        (var-set total-network-capacity (+ (var-get total-network-capacity) capacity))
        (var-set active-systems-count (+ (var-get active-systems-count) u1))
        
        (ok "Storage system registered successfully")
    )
)

;; Update system charge level
(define-public (update-charge-level (charge-level uint))
    (let
        (
            (system-data (unwrap! (map-get? storage-systems tx-sender) ERR-NOT-FOUND))
        )
        (asserts! (<= charge-level (get capacity system-data)) ERR-INVALID-CHARGE-LEVEL)
        
        ;; Update charge level and timestamp
        (map-set storage-systems tx-sender
            (merge system-data {
                current-charge: charge-level,
                last-updated: stacks-block-height
            })
        )
        
        (ok charge-level)
    )
)

;; Create optimized charging schedule
(define-public (create-charging-schedule 
    (start-time uint) 
    (end-time uint) 
    (target-charge uint))
    (let
        (
            (system-data (unwrap! (map-get? storage-systems tx-sender) ERR-NOT-FOUND))
            (current-demand (var-get grid-demand))
            (renewable-available (var-get renewable-forecast))
            (priority-level (calculate-charging-priority current-demand renewable-available))
        )
        (asserts! (get is-active system-data) ERR-SYSTEM-OFFLINE)
        (asserts! (< start-time end-time) ERR-INVALID-SCHEDULE)
        (asserts! (<= target-charge (get capacity system-data)) ERR-INVALID-CHARGE-LEVEL)
        
        ;; Create optimized schedule
        (map-set charging-schedules tx-sender
            {
                start-time: start-time,
                end-time: end-time,
                target-charge: target-charge,
                priority: priority-level,
                grid-signal: (if (var-get peak-hours) "reduce" "normal")
            }
        )
        
        (ok "Charging schedule optimized")
    )
)

;; Enroll in demand response program
(define-public (enroll-demand-response (commitment-level uint))
    (let
        (
            (system-data (unwrap! (map-get? storage-systems tx-sender) ERR-NOT-FOUND))
        )
        (asserts! (get is-active system-data) ERR-SYSTEM-OFFLINE)
        (asserts! (<= commitment-level u100) ERR-INVALID-CAPACITY)
        
        ;; Enroll in demand response
        (map-set demand-response-participants tx-sender
            {
                enrolled: true,
                commitment-level: commitment-level,
                response-history: u0,
                last-participation: stacks-block-height,
                rewards-earned: u0
            }
        )
        
        (ok "Enrolled in demand response program")
    )
)

;; Activate emergency backup protocols
(define-public (activate-emergency-backup)
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        
        ;; Set emergency status
        (var-set emergency-active true)
        
        ;; Calculate and allocate emergency power
        (let
            (
                (total-available-power (calculate-available-emergency-power))
            )
            ;; Emergency allocation logic would distribute power based on priority
            (ok total-available-power)
        )
    )
)

;; Deactivate emergency protocols
(define-public (deactivate-emergency-backup)
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        (var-set emergency-active false)
        (ok "Emergency backup deactivated")
    )
)

;; Update grid conditions for optimization
(define-public (update-grid-conditions 
    (demand uint) 
    (renewable-forecast-new uint) 
    (is-peak-hours bool))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
        
        ;; Update grid condition variables
        (var-set grid-demand demand)
        (var-set renewable-forecast renewable-forecast-new)
        (var-set peak-hours is-peak-hours)
        
        (ok "Grid conditions updated")
    )
)

;; Private function to calculate charging priority
(define-private (calculate-charging-priority (demand uint) (renewable uint))
    (if (> demand u80)
        u1  ;; High priority during high demand
        (if (> renewable u70)
            u3  ;; Normal priority with high renewable
            u2  ;; Medium priority
        )
    )
)

;; Private function to calculate available emergency power
(define-private (calculate-available-emergency-power)
    ;; Simplified calculation - would be more complex in production
    (/ (var-get total-network-capacity) u2)
)

;; Read-only functions

;; Get storage system information
(define-read-only (get-storage-system (system-principal principal))
    (map-get? storage-systems system-principal)
)

;; Get charging schedule
(define-read-only (get-charging-schedule (system-principal principal))
    (map-get? charging-schedules system-principal)
)

;; Get demand response participation
(define-read-only (get-demand-response-status (system-principal principal))
    (map-get? demand-response-participants system-principal)
)

;; Get network statistics
(define-read-only (get-network-stats)
    {
        total-capacity: (var-get total-network-capacity),
        active-systems: (var-get active-systems-count),
        emergency-active: (var-get emergency-active),
        grid-demand: (var-get grid-demand),
        renewable-forecast: (var-get renewable-forecast)
    }
)

;; Get emergency allocation
(define-read-only (get-emergency-allocation (system-principal principal))
    (map-get? emergency-allocations system-principal)
)

;; Check if system can provide emergency power
(define-read-only (can-provide-emergency-power (system-principal principal))
    (match (map-get? storage-systems system-principal)
        system-data
        (and 
            (get is-active system-data)
            (> (get current-charge system-data) u20)
            (>= (get emergency-priority system-data) u3)
        )
        false
    )
)
