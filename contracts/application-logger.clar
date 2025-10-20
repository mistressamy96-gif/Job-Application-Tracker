;; Application Logger Contract
;; Record job applications with company details and dates

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))

;; Data Variables
(define-data-var next-application-id uint u1)
(define-data-var total-applications uint u0)

;; Data Maps
(define-map job-applications
    uint
    {
        applicant: principal,
        company-name: (string-utf8 100),
        position-title: (string-utf8 100),
        job-description: (string-utf8 500),
        application-date: uint,
        expected-salary: uint,
        application-status: (string-utf8 20),
        contact-person: (string-utf8 100),
        contact-email: (string-utf8 100),
        job-location: (string-utf8 100),
        employment-type: (string-utf8 20),
        industry: (string-utf8 50),
        skills-required: (string-utf8 300),
        experience-level: (string-utf8 20),
        application-source: (string-utf8 50),
        notes: (string-utf8 300),
        created-at: uint,
        updated-at: uint
    }
)

(define-map user-application-counts principal uint)
(define-map company-application-counts (string-utf8 100) uint)
(define-map status-counts (string-utf8 20) uint)
(define-map user-stats
    principal
    {
        total-applications: uint,
        active-applications: uint,
        interviews-scheduled: uint,
        offers-received: uint,
        applications-closed: uint,
        success-rate: uint,
        last-application-date: uint
    }
)

(define-map industry-stats
    (string-utf8 50)
    {
        total-applications: uint,
        average-salary-expectation: uint,
        common-skills: (string-utf8 300),
        success-rate: uint
    }
)

;; Private Functions
(define-private (is-valid-status (status (string-utf8 20)))
    (or
        (is-eq status u"applied")
        (is-eq status u"under-review")
        (is-eq status u"interview-scheduled")
        (is-eq status u"interview-completed")
        (is-eq status u"follow-up-sent")
        (is-eq status u"offer-received")
        (is-eq status u"offer-accepted")
        (is-eq status u"offer-rejected")
        (is-eq status u"application-rejected")
        (is-eq status u"application-withdrawn")
    )
)

(define-private (is-valid-employment-type (employment-type (string-utf8 20)))
    (or
        (is-eq employment-type u"full-time")
        (is-eq employment-type u"part-time")
        (is-eq employment-type u"contract")
        (is-eq employment-type u"internship")
        (is-eq employment-type u"freelance")
        (is-eq employment-type u"remote")
    )
)

(define-private (is-valid-experience-level (level (string-utf8 20)))
    (or
        (is-eq level u"entry")
        (is-eq level u"junior")
        (is-eq level u"mid")
        (is-eq level u"senior")
        (is-eq level u"lead")
        (is-eq level u"executive")
    )
)

(define-private (update-user-statistics (user principal) (increment bool) (status (string-utf8 20)))
    (let
        (
            (current-stats (default-to
                {
                    total-applications: u0,
                    active-applications: u0,
                    interviews-scheduled: u0,
                    offers-received: u0,
                    applications-closed: u0,
                    success-rate: u0,
                    last-application-date: u0
                }
                (map-get? user-stats user)
            ))
            (total-change (if increment u1 u0))
            (new-total (if increment
                (+ (get total-applications current-stats) u1)
                (get total-applications current-stats)
            ))
            (active-change (if (or (is-eq status u"applied") (is-eq status u"under-review") (is-eq status u"interview-scheduled"))
                (if increment u1 (- u0 u1))
                u0
            ))
            (interview-change (if (is-eq status u"interview-scheduled")
                (if increment u1 u0)
                u0
            ))
            (offer-change (if (is-eq status u"offer-received")
                (if increment u1 u0)
                u0
            ))
            (closed-change (if (or (is-eq status u"offer-accepted") (is-eq status u"offer-rejected") (is-eq status u"application-rejected"))
                (if increment u1 u0)
                u0
            ))
        )
        (map-set user-stats user
            {
                total-applications: new-total,
                active-applications: (+ (get active-applications current-stats) active-change),
                interviews-scheduled: (+ (get interviews-scheduled current-stats) interview-change),
                offers-received: (+ (get offers-received current-stats) offer-change),
                applications-closed: (+ (get applications-closed current-stats) closed-change),
                success-rate: (if (> new-total u0)
                    (/ (* (+ (get offers-received current-stats) offer-change) u100) new-total)
                    u0
                ),
                last-application-date: (if increment stacks-block-height (get last-application-date current-stats))
            }
        )
        (ok true)
    )
)

(define-private (update-industry-statistics (industry (string-utf8 50)) (salary uint) (skills (string-utf8 300)) (increment bool))
    (let
        (
            (current-stats (default-to
                {
                    total-applications: u0,
                    average-salary-expectation: u0,
                    common-skills: u"",
                    success-rate: u0
                }
                (map-get? industry-stats industry)
            ))
            (new-total (if increment
                (+ (get total-applications current-stats) u1)
                (get total-applications current-stats)
            ))
            (total-salary (if increment
                (+ (* (get average-salary-expectation current-stats) (get total-applications current-stats)) salary)
                (* (get average-salary-expectation current-stats) (get total-applications current-stats))
            ))
            (new-average (if (> new-total u0) (/ total-salary new-total) u0))
        )
        (map-set industry-stats industry
            {
                total-applications: new-total,
                average-salary-expectation: new-average,
                common-skills: skills,
                success-rate: (get success-rate current-stats)
            }
        )
        (ok true)
    )
)

;; Public Functions

;; Log a new job application
(define-public (log-application
    (company-name (string-utf8 100))
    (position-title (string-utf8 100))
    (job-description (string-utf8 500))
    (expected-salary uint)
    (contact-person (string-utf8 100))
    (contact-email (string-utf8 100))
    (job-location (string-utf8 100))
    (employment-type (string-utf8 20))
    (industry (string-utf8 50))
    (skills-required (string-utf8 300))
    (experience-level (string-utf8 20))
    (application-source (string-utf8 50))
    (notes (string-utf8 300))
)
    (let
        (
            (application-id (var-get next-application-id))
            (current-time stacks-block-height)
        )
        (asserts! (> (len company-name) u0) err-invalid-input)
        (asserts! (> (len position-title) u0) err-invalid-input)
        (asserts! (is-valid-employment-type employment-type) err-invalid-input)
        (asserts! (is-valid-experience-level experience-level) err-invalid-input)
        (asserts! (> expected-salary u0) err-invalid-input)
        
        (map-set job-applications application-id
            {
                applicant: tx-sender,
                company-name: company-name,
                position-title: position-title,
                job-description: job-description,
                application-date: current-time,
                expected-salary: expected-salary,
                application-status: u"applied",
                contact-person: contact-person,
                contact-email: contact-email,
                job-location: job-location,
                employment-type: employment-type,
                industry: industry,
                skills-required: skills-required,
                experience-level: experience-level,
                application-source: application-source,
                notes: notes,
                created-at: current-time,
                updated-at: current-time
            }
        )
        
        ;; Update counters and statistics
        (var-set next-application-id (+ application-id u1))
        (var-set total-applications (+ (var-get total-applications) u1))
        
        ;; Update user application count
        (map-set user-application-counts tx-sender
            (+ (default-to u0 (map-get? user-application-counts tx-sender)) u1)
        )
        
        ;; Update company application count
        (map-set company-application-counts company-name
            (+ (default-to u0 (map-get? company-application-counts company-name)) u1)
        )
        
        ;; Update status count
        (map-set status-counts u"applied"
            (+ (default-to u0 (map-get? status-counts u"applied")) u1)
        )
        
        ;; Update user statistics
        (unwrap! (update-user-statistics tx-sender true u"applied") err-invalid-input)
        
        ;; Update industry statistics
        (unwrap! (update-industry-statistics industry expected-salary skills-required true) err-invalid-input)
        
        (ok application-id)
    )
)

;; Update application status
(define-public (update-application-status (application-id uint) (new-status (string-utf8 20)))
    (let
        (
            (application (unwrap! (map-get? job-applications application-id) err-not-found))
            (old-status (get application-status application))
        )
        (asserts! (is-eq (get applicant application) tx-sender) err-unauthorized)
        (asserts! (is-valid-status new-status) err-invalid-status)
        
        (map-set job-applications application-id
            (merge application
                {
                    application-status: new-status,
                    updated-at: stacks-block-height
                }
            )
        )
        
        ;; Update status counts
        (map-set status-counts old-status
            (- (default-to u1 (map-get? status-counts old-status)) u1)
        )
        (map-set status-counts new-status
            (+ (default-to u0 (map-get? status-counts new-status)) u1)
        )
        
        ;; Update user statistics based on new status
        (unwrap! (update-user-statistics tx-sender true new-status) err-invalid-input)
        
        (ok true)
    )
)

;; Update application notes
(define-public (update-application-notes (application-id uint) (new-notes (string-utf8 300)))
    (let
        (
            (application (unwrap! (map-get? job-applications application-id) err-not-found))
        )
        (asserts! (is-eq (get applicant application) tx-sender) err-unauthorized)
        
        (map-set job-applications application-id
            (merge application
                {
                    notes: new-notes,
                    updated-at: stacks-block-height
                }
            )
        )
        
        (ok true)
    )
)

;; Update expected salary
(define-public (update-expected-salary (application-id uint) (new-salary uint))
    (let
        (
            (application (unwrap! (map-get? job-applications application-id) err-not-found))
        )
        (asserts! (is-eq (get applicant application) tx-sender) err-unauthorized)
        (asserts! (> new-salary u0) err-invalid-input)
        
        (map-set job-applications application-id
            (merge application
                {
                    expected-salary: new-salary,
                    updated-at: stacks-block-height
                }
            )
        )
        
        (ok true)
    )
)

;; Delete application (only if status is applied and within 24 hours)
(define-public (delete-application (application-id uint))
    (let
        (
            (application (unwrap! (map-get? job-applications application-id) err-not-found))
        )
        (asserts! (is-eq (get applicant application) tx-sender) err-unauthorized)
        (asserts! (is-eq (get application-status application) u"applied") err-invalid-input)
        (asserts! (< (- stacks-block-height (get created-at application)) u144) err-invalid-input) ;; ~1 day
        
        ;; Update counters
        (var-set total-applications (- (var-get total-applications) u1))
        
        ;; Update user application count
        (let ((current-count (default-to u1 (map-get? user-application-counts tx-sender))))
            (map-set user-application-counts tx-sender
                (if (> current-count u0) (- current-count u1) u0)
            )
        )
        
        ;; Update company application count
        (let ((current-count (default-to u1 (map-get? company-application-counts (get company-name application)))))
            (map-set company-application-counts (get company-name application)
                (if (> current-count u0) (- current-count u1) u0)
            )
        )
        
        ;; Delete the application
        (map-delete job-applications application-id)
        
        (ok true)
    )
)

;; Read-only functions

;; Get application by ID
(define-read-only (get-application (application-id uint))
    (map-get? job-applications application-id)
)

;; Get user's application count
(define-read-only (get-user-application-count (user principal))
    (default-to u0 (map-get? user-application-counts user))
)

;; Get applications by company
(define-read-only (get-company-application-count (company (string-utf8 100)))
    (default-to u0 (map-get? company-application-counts company))
)

;; Get applications by status
(define-read-only (get-status-count (status (string-utf8 20)))
    (default-to u0 (map-get? status-counts status))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

;; Get industry statistics
(define-read-only (get-industry-stats (industry (string-utf8 50)))
    (map-get? industry-stats industry)
)

;; Get total applications
(define-read-only (get-total-applications)
    (var-get total-applications)
)

;; Check if user owns application
(define-read-only (is-application-owner (application-id uint) (user principal))
    (match (map-get? job-applications application-id)
        application (is-eq (get applicant application) user)
        false
    )
)

;; Get applications by status for user
(define-read-only (get-user-applications-by-status (user principal) (status (string-utf8 20)))
    ;; This would require a more complex implementation with iteration
    ;; For now, we return success indicating the function exists
    (ok true)
)

;; Calculate success rate for user
(define-read-only (get-user-success-rate (user principal))
    (match (map-get? user-stats user)
        stats
        (let
            (
                (total (get total-applications stats))
                (offers (get offers-received stats))
            )
            (if (> total u0)
                (/ (* offers u100) total)
                u0
            )
        )
        u0
    )
)

;; Get application age in days
(define-read-only (get-application-age (application-id uint))
    (match (map-get? job-applications application-id)
        application
        (- stacks-block-height (get application-date application))
        u0
    )
)

;; title: application-logger
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

