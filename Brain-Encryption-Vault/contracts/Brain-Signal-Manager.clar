;; Neural Interface Registry and Data Management Contract
;; Manages registration, permissions, and secure data storage for brain-computer interface devices
;; Provides comprehensive access control, data retention policies, and emergency protocols

;; Error constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-DEVICE-NOT-FOUND (err u101))
(define-constant ERR-DEVICE-ALREADY-REGISTERED (err u102))
(define-constant ERR-INVALID-DEVICE-TYPE (err u103))
(define-constant ERR-INVALID-DATA-TYPE (err u104))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u105))
(define-constant ERR-DEVICE-NOT-ACTIVE (err u106))
(define-constant ERR-DATA-RETENTION-EXPIRED (err u107))
(define-constant ERR-RESEARCHER-NOT-AUTHORIZED (err u108))
(define-constant ERR-RESEARCH-ACCESS-DENIED (err u109))
(define-constant ERR-EMERGENCY-MODE-REQUIRED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))

;; Contract governance
(define-constant contract-owner tx-sender)

;; Device operational states
(define-constant device-status-active u1)
(define-constant device-status-inactive u2)
(define-constant device-status-maintenance u3)
(define-constant device-status-emergency u4)

;; Neural data classification types
(define-constant data-type-neural u1)
(define-constant data-type-motor u2)
(define-constant data-type-sensory u3)
(define-constant data-type-cognitive u4)

;; Permission hierarchy levels
(define-constant permission-level-owner u100)
(define-constant permission-level-medical u50)
(define-constant permission-level-researcher u25)
(define-constant permission-level-emergency u75)

;; State variables for contract configuration
(define-data-var is-contract-paused bool false)
(define-data-var is-emergency-mode-active bool false)
(define-data-var neural-data-retention-days uint u90)
(define-data-var minimum-quality-score-threshold uint u70)

;; Core device registry mapping
(define-map neural-interface-devices 
    { device-identifier: (string-ascii 64) }
    {
        device-owner: principal,
        interface-type: uint,
        operational-status: uint,
        last-heartbeat-block: uint,
        device-encryption-key: (string-ascii 128),
        firmware-version-string: (string-ascii 32),
        registration-block-height: uint,
        last-update-block-height: uint
    }
)

;; Access control permissions mapping
(define-map device-access-permissions
    { authorized-user: principal, device-identifier: (string-ascii 64) }
    {
        access-level: uint,
        permission-grantor: principal,
        grant-block-height: uint,
        expiration-block-height: (optional uint),
        allowed-data-types: (list 10 uint)
    }
)

;; Encrypted neural data storage
(define-map brain-computer-interface-data
    { device-identifier: (string-ascii 64), data-timestamp: uint }
    {
        neural-data-type: uint,
        content-hash: (string-ascii 128),
        encrypted-payload: (string-ascii 1024),
        data-quality-score: uint,
        recording-principal: principal,
        retention-expiry-block: uint
    }
)

;; Research institution authorizations
(define-map certified-research-principals
    { researcher-principal: principal }
    {
        affiliated-institution: (string-ascii 128),
        research-focus-area: (string-ascii 256),
        security-clearance-level: uint,
        authorization-grantor: principal,
        authorization-block-height: uint,
        authorization-expiry-block: uint
    }
)

;; Device performance metrics and analytics
(define-map interface-device-metrics
    { device-identifier: (string-ascii 64) }
    {
        cumulative-data-recordings: uint,
        most-recent-data-block: uint,
        mean-quality-score: uint,
        operational-uptime-percentage: uint,
        maintenance-event-count: uint
    }
)

;; Validation helper: verify contract owner
(define-private (verify-contract-ownership)
    (is-eq tx-sender contract-owner)
)

;; Validation helper: ensure principal is valid
(define-private (validate-principal-address (user-principal principal))
    (not (is-eq user-principal 'SP000000000000000000002Q6VF78))
)

;; Validation helper: check optional uint values
(define-private (validate-optional-uint-value (optional-value (optional uint)))
    (match optional-value
        valid-value (> valid-value u0)
        true
    )
)

;; Validation helper: verify uint is non-negative
(define-private (validate-uint-value (numeric-value uint))
    (>= numeric-value u0)
)

;; Validation helper: ensure device ID meets requirements
(define-private (validate-device-identifier (device-id (string-ascii 64)))
    (and 
        (> (len device-id) u0)
        (<= (len device-id) u64)
    )
)

;; Validation helper: check string input constraints
(define-private (validate-string-length (input-string (string-ascii 1024)) (maximum-length uint))
    (and 
        (> (len input-string) u0)
        (<= (len input-string) maximum-length)
    )
)

;; Validation helper: verify data types list
(define-private (validate-neural-data-types-list (data-type-list (list 10 uint)))
    (fold verify-single-data-type data-type-list true)
)

;; Validation helper: check individual data type validity
(define-private (verify-single-data-type (data-type uint) (accumulator bool))
    (and accumulator (check-data-type-validity data-type))
)

;; Validation helper: verify device type is within range
(define-private (check-device-type-validity (device-type uint))
    (and (>= device-type u1) (<= device-type u10))
)

;; Validation helper: verify neural data type is recognized
(define-private (check-data-type-validity (data-type uint))
    (or 
        (is-eq data-type data-type-neural)
        (is-eq data-type data-type-motor)
        (is-eq data-type data-type-sensory)
        (is-eq data-type data-type-cognitive)
    )
)

;; Authorization check: verify user has required permission level for device
(define-private (verify-device-authorization (device-id (string-ascii 64)) (required-access-level uint))
    (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) false))
          (permission-record (map-get? device-access-permissions { authorized-user: tx-sender, device-identifier: device-id })))
        (or 
            (is-eq tx-sender (get device-owner device-record))
            (match permission-record
                user-permission
                (and 
                    (>= (get access-level user-permission) required-access-level)
                    (match (get expiration-block-height user-permission)
                        expiry-block (> expiry-block stacks-block-height)
                        true
                    )
                )
                false
            )
        )
    )
)

;; Calculate data retention expiration block height
(define-private (compute-retention-expiry-block)
    (+ stacks-block-height (* (var-get neural-data-retention-days) u144))
)

;; Update device performance analytics after data recording
(define-private (refresh-device-performance-metrics (device-id (string-ascii 64)) (recording-quality-score uint))
    (let ((existing-metrics (default-to 
            { 
                cumulative-data-recordings: u0, 
                most-recent-data-block: u0, 
                mean-quality-score: u0,
                operational-uptime-percentage: u100,
                maintenance-event-count: u0 
            } 
            (map-get? interface-device-metrics { device-identifier: device-id }))))
        (map-set interface-device-metrics
            { device-identifier: device-id }
            (merge existing-metrics
                {
                    cumulative-data-recordings: (+ (get cumulative-data-recordings existing-metrics) u1),
                    most-recent-data-block: stacks-block-height,
                    mean-quality-score: (/ 
                        (+ (* (get mean-quality-score existing-metrics) (get cumulative-data-recordings existing-metrics)) recording-quality-score)
                        (+ (get cumulative-data-recordings existing-metrics) u1)
                    )
                }
            )
        )
    )
)

;; Register a new brain-computer interface device
(define-public (register-neural-interface-device 
    (device-id (string-ascii 64))
    (interface-type uint)
    (encryption-key (string-ascii 128))
    (firmware-version (string-ascii 32)))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (asserts! (validate-string-length encryption-key u128) ERR-INVALID-INPUT)
        (asserts! (validate-string-length firmware-version u32) ERR-INVALID-INPUT)
        (asserts! (not (var-get is-contract-paused)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-none (map-get? neural-interface-devices { device-identifier: device-id })) ERR-DEVICE-ALREADY-REGISTERED)
        (asserts! (check-device-type-validity interface-type) ERR-INVALID-DEVICE-TYPE)
        
        (map-set neural-interface-devices 
            { device-identifier: device-id }
            {
                device-owner: tx-sender,
                interface-type: interface-type,
                operational-status: device-status-active,
                last-heartbeat-block: stacks-block-height,
                device-encryption-key: encryption-key,
                firmware-version-string: firmware-version,
                registration-block-height: stacks-block-height,
                last-update-block-height: stacks-block-height
            }
        )
        
        (map-set interface-device-metrics
            { device-identifier: device-id }
            {
                cumulative-data-recordings: u0,
                most-recent-data-block: stacks-block-height,
                mean-quality-score: u0,
                operational-uptime-percentage: u100,
                maintenance-event-count: u0
            }
        )
        
        (print { event: "device-registered", device-id: device-id, owner: tx-sender })
        (ok true)
    )
)

;; Modify operational status of registered device
(define-public (modify-device-operational-status (device-id (string-ascii 64)) (updated-status uint))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (verify-device-authorization device-id permission-level-medical) ERR-INSUFFICIENT-PERMISSIONS)
            (asserts! (<= updated-status u4) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set neural-interface-devices 
                { device-identifier: device-id }
                (merge device-record { operational-status: updated-status, last-update-block-height: stacks-block-height })
            )
            
            (if (is-eq updated-status device-status-maintenance)
                (let ((current-metrics (unwrap! (map-get? interface-device-metrics { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
                    (map-set interface-device-metrics
                        { device-identifier: device-id }
                        (merge current-metrics
                            { maintenance-event-count: (+ (get maintenance-event-count current-metrics) u1) }
                        )
                    )
                )
                true
            )
            
            (print { event: "device-status-updated", device-id: device-id, new-status: updated-status })
            (ok true)
        )
    )
)

;; Update device heartbeat to confirm connectivity
(define-public (submit-device-heartbeat-signal (device-id (string-ascii 64)))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (is-eq tx-sender (get device-owner device-record)) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set neural-interface-devices 
                { device-identifier: device-id }
                (merge device-record { last-heartbeat-block: stacks-block-height, last-update-block-height: stacks-block-height })
            )
            
            (ok true)
        )
    )
)

;; Grant access permissions to another user for a device
(define-public (assign-device-access-permission
    (device-id (string-ascii 64))
    (authorized-user principal)
    (access-level uint)
    (expiration-block (optional uint))
    (permitted-data-types (list 10 uint)))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (asserts! (validate-principal-address authorized-user) ERR-INVALID-INPUT)
        (asserts! (validate-optional-uint-value expiration-block) ERR-INVALID-INPUT)
        (asserts! (validate-neural-data-types-list permitted-data-types) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (is-eq tx-sender (get device-owner device-record)) ERR-UNAUTHORIZED-ACCESS)
            (asserts! (<= access-level permission-level-owner) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set device-access-permissions
                { authorized-user: authorized-user, device-identifier: device-id }
                {
                    access-level: access-level,
                    permission-grantor: tx-sender,
                    grant-block-height: stacks-block-height,
                    expiration-block-height: expiration-block,
                    allowed-data-types: permitted-data-types
                }
            )
            
            (print { event: "permission-granted", device-id: device-id, user: authorized-user, permission-level: access-level })
            (ok true)
        )
    )
)

;; Revoke previously granted device access permissions
(define-public (remove-device-access-permission (device-id (string-ascii 64)) (authorized-user principal))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (asserts! (validate-principal-address authorized-user) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (is-eq tx-sender (get device-owner device-record)) ERR-UNAUTHORIZED-ACCESS)
            
            (map-delete device-access-permissions { authorized-user: authorized-user, device-identifier: device-id })
            (print { event: "permission-revoked", device-id: device-id, user: authorized-user })
            (ok true)
        )
    )
)

;; Store encrypted neural recording data
(define-public (record-brain-interface-data
    (device-id (string-ascii 64))
    (neural-data-type uint)
    (content-hash (string-ascii 128))
    (encrypted-payload (string-ascii 1024))
    (recording-quality-score uint))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (asserts! (validate-string-length content-hash u128) ERR-INVALID-INPUT)
        (asserts! (validate-string-length encrypted-payload u1024) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (not (var-get is-contract-paused)) ERR-UNAUTHORIZED-ACCESS)
            (asserts! (verify-device-authorization device-id permission-level-medical) ERR-INSUFFICIENT-PERMISSIONS)
            (asserts! (check-data-type-validity neural-data-type) ERR-INVALID-DATA-TYPE)
            (asserts! (is-eq (get operational-status device-record) device-status-active) ERR-DEVICE-NOT-ACTIVE)
            (asserts! (>= recording-quality-score (var-get minimum-quality-score-threshold)) ERR-UNAUTHORIZED-ACCESS)
            
            (map-set brain-computer-interface-data
                { device-identifier: device-id, data-timestamp: stacks-block-height }
                {
                    neural-data-type: neural-data-type,
                    content-hash: content-hash,
                    encrypted-payload: encrypted-payload,
                    data-quality-score: recording-quality-score,
                    recording-principal: tx-sender,
                    retention-expiry-block: (compute-retention-expiry-block)
                }
            )
            
            (refresh-device-performance-metrics device-id recording-quality-score)
            
            (print { event: "neural-data-stored", device-id: device-id, data-type: neural-data-type, quality-score: recording-quality-score })
            (ok true)
        )
    )
)

;; Retrieve stored neural data recording
(define-public (retrieve-neural-data-recording (device-id (string-ascii 64)) (recording-timestamp uint))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (let ((data-record (unwrap! (map-get? brain-computer-interface-data { device-identifier: device-id, data-timestamp: recording-timestamp }) ERR-DEVICE-NOT-FOUND))
              (has-authorization (verify-device-authorization device-id permission-level-researcher)))
            (asserts! has-authorization ERR-INSUFFICIENT-PERMISSIONS)
            (asserts! (> (get retention-expiry-block data-record) stacks-block-height) ERR-DATA-RETENTION-EXPIRED)
            
            (ok data-record)
        )
    )
)

;; Authorize a researcher for data access
(define-public (certify-research-principal
    (researcher-principal principal)
    (affiliated-institution (string-ascii 128))
    (research-focus (string-ascii 256))
    (clearance-level uint)
    (authorization-expiry uint))
    (begin
        (asserts! (validate-principal-address researcher-principal) ERR-INVALID-INPUT)
        (asserts! (validate-string-length affiliated-institution u128) ERR-INVALID-INPUT)
        (asserts! (validate-string-length research-focus u256) ERR-INVALID-INPUT)
        (asserts! (validate-uint-value authorization-expiry) ERR-INVALID-INPUT)
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (<= clearance-level permission-level-researcher) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set certified-research-principals
            { researcher-principal: researcher-principal }
            {
                affiliated-institution: affiliated-institution,
                research-focus-area: research-focus,
                security-clearance-level: clearance-level,
                authorization-grantor: tx-sender,
                authorization-block-height: stacks-block-height,
                authorization-expiry-block: authorization-expiry
            }
        )
        
        (print { event: "researcher-authorized", researcher: researcher-principal, institution: affiliated-institution })
        (ok true)
    )
)

;; Request temporary research access to device data
(define-public (request-temporary-research-access
    (device-id (string-ascii 64))
    (requested-data-types (list 10 uint))
    (research-purpose (string-ascii 256)))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (asserts! (validate-neural-data-types-list requested-data-types) ERR-INVALID-INPUT)
        (asserts! (validate-string-length research-purpose u256) ERR-INVALID-INPUT)
        (let ((researcher-credentials (unwrap! (map-get? certified-research-principals { researcher-principal: tx-sender }) ERR-RESEARCHER-NOT-AUTHORIZED))
              (device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (> (get authorization-expiry-block researcher-credentials) stacks-block-height) ERR-RESEARCH-ACCESS-DENIED)
            
            (map-set device-access-permissions
                { authorized-user: tx-sender, device-identifier: device-id }
                {
                    access-level: permission-level-researcher,
                    permission-grantor: contract-owner,
                    grant-block-height: stacks-block-height,
                    expiration-block-height: (some (+ stacks-block-height u1440)),
                    allowed-data-types: requested-data-types
                }
            )
            
            (print { event: "research-access-granted", researcher: tx-sender, device-id: device-id, purpose: research-purpose })
            (ok true)
        )
    )
)

;; Activate emergency access protocol for device
(define-public (activate-emergency-device-access (device-id (string-ascii 64)))
    (begin
        (asserts! (validate-device-identifier device-id) ERR-INVALID-INPUT)
        (let ((device-record (unwrap! (map-get? neural-interface-devices { device-identifier: device-id }) ERR-DEVICE-NOT-FOUND)))
            (asserts! (var-get is-emergency-mode-active) ERR-EMERGENCY-MODE-REQUIRED)
            (asserts! (or 
                (verify-contract-ownership)
                (verify-device-authorization device-id permission-level-emergency)
            ) ERR-INSUFFICIENT-PERMISSIONS)
            
            (map-set neural-interface-devices 
                { device-identifier: device-id }
                (merge device-record { operational-status: device-status-emergency, last-update-block-height: stacks-block-height })
            )
            
            (print { event: "emergency-access-activated", device-id: device-id, accessor: tx-sender })
            (ok true)
        )
    )
)

;; Toggle emergency mode for the entire contract
(define-public (toggle-contract-emergency-mode)
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (var-set is-emergency-mode-active (not (var-get is-emergency-mode-active)))
        (print { event: "emergency-mode-toggled", status: (var-get is-emergency-mode-active) })
        (ok (var-get is-emergency-mode-active))
    )
)

;; Pause all contract operations
(define-public (pause-contract-operations)
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (var-set is-contract-paused true)
        (print { event: "contract-paused" })
        (ok true)
    )
)

;; Resume contract operations
(define-public (resume-contract-operations)
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (var-set is-contract-paused false)
        (print { event: "contract-unpaused" })
        (ok true)
    )
)

;; Configure data retention period
(define-public (configure-data-retention-period (retention-days uint))
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (and (>= retention-days u30) (<= retention-days u365)) ERR-UNAUTHORIZED-ACCESS)
        (var-set neural-data-retention-days retention-days)
        (print { event: "data-retention-updated", new-days: retention-days })
        (ok true)
    )
)

;; Set minimum quality threshold for data recordings
(define-public (set-minimum-quality-threshold (quality-threshold uint))
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (<= quality-threshold u100) ERR-UNAUTHORIZED-ACCESS)
        (var-set minimum-quality-score-threshold quality-threshold)
        (print { event: "min-quality-score-updated", new-score: quality-threshold })
        (ok true)
    )
)

;; Query device registration information
(define-read-only (query-device-registration (device-id (string-ascii 64)))
    (if (validate-device-identifier device-id)
        (map-get? neural-interface-devices { device-identifier: device-id })
        none
    )
)

;; Query user permissions for specific device
(define-read-only (query-user-device-permissions (user-principal principal) (device-id (string-ascii 64)))
    (if (and (validate-principal-address user-principal) (validate-device-identifier device-id))
        (map-get? device-access-permissions { authorized-user: user-principal, device-identifier: device-id })
        none
    )
)

;; Query device performance analytics
(define-read-only (query-device-performance-analytics (device-id (string-ascii 64)))
    (if (validate-device-identifier device-id)
        (map-get? interface-device-metrics { device-identifier: device-id })
        none
    )
)

;; Query researcher certification information
(define-read-only (query-researcher-certification (researcher-principal principal))
    (map-get? certified-research-principals { researcher-principal: researcher-principal })
)

;; Check if contract is currently paused
(define-read-only (query-contract-pause-status)
    (var-get is-contract-paused)
)

;; Check if emergency mode is active
(define-read-only (query-emergency-mode-status)
    (var-get is-emergency-mode-active)
)

;; Get current data retention period
(define-read-only (query-data-retention-period)
    (var-get neural-data-retention-days)
)

;; Get minimum quality score threshold
(define-read-only (query-quality-score-threshold)
    (var-get minimum-quality-score-threshold)
)

;; Verify if user is authorized for device access
(define-read-only (verify-user-device-authorization (device-id (string-ascii 64)) (user-principal principal))
    (if (and (validate-device-identifier device-id) (validate-principal-address user-principal))
        (let ((device-record (map-get? neural-interface-devices { device-identifier: device-id }))
              (permission-record (map-get? device-access-permissions { authorized-user: user-principal, device-identifier: device-id })))
            (match device-record
                device-info
                (or 
                    (is-eq user-principal (get device-owner device-info))
                    (match permission-record
                        permission-info
                        (match (get expiration-block-height permission-info)
                            expiry-block (> expiry-block stacks-block-height)
                            true
                        )
                        false
                    )
                )
                false
            )
        )
        false
    )
)