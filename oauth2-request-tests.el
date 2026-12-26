;;; oauth2-request-tests.el --- Test definitions for oauth2-request  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/oauth2-request.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Test definitions for `oauth2-request'.


;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'oauth2-request)

(defconst oauth2-request-test-url "https://api.example.test/data")

(defun oauth2-request-test-unexpected (&rest _args)
  "Fail if a dependency is called when the test expects no call."
  (ert-fail "Unexpected dependency call"))

(ert-deftest oauth2-request-dispatches-valid-bearer-token ()
  (let* ((headers '(("Accept" . "application/json") ("X-Example" . "visible")))
         (callback #'ignore)
         (response (make-request-response))
         (token (make-oauth2-token :access-token "AbC-._~+/09=="))
         (settings (list :headers headers :success callback :type "POST"
                         :params '(("page" . 2)) :timeout 5))
         (saved-settings (copy-tree settings))
         (request-log-level 'trace)
         (request-message-level 'debug)
         (oauth2-debug 'trivia)
         events)
    (cl-letf (((symbol-function 'oauth2-refresh-access)
               (lambda (given host)
                 (should (eq given token))
                 (should (equal host "api.example.test"))
                 (should-not oauth2-debug)
                 (push 'refresh events)
                 token))
              ((symbol-function 'request)
               (lambda (url &rest args)
                 (push 'request events)
                 (should (equal url oauth2-request-test-url))
                 (should (equal (plist-get args :headers)
                                (cons '("Authorization" . "Bearer AbC-._~+/09==")
                                      headers)))
                 (should (eq (plist-get args :success) callback))
                 (should (equal (plist-get args :type) "POST"))
                 (should (equal (plist-get args :params) '(("page" . 2))))
                 (should (= (plist-get args :timeout) 5))
                 (should-not (plist-get args :sync))
                 (should (= request-log-level -1))
                 (should (= request-message-level -1))
                 response)))
      (should (eq (apply #'oauth2-request token oauth2-request-test-url settings)
                  response)))
    (should (equal events '(request refresh)))
    (should (equal settings saved-settings))
    (should (eq request-log-level 'trace))
    (should (eq request-message-level 'debug))
    (should (eq oauth2-debug 'trivia))))

(ert-deftest oauth2-request-sync-uses-refreshed-host-entry ()
  (let ((original (make-oauth2-token :access-token "original"))
        (refreshed (make-oauth2-token
                    :access-token "legacy-slot"
                    :request-cache '(other.example.test (:access-token "other")
                                     api.example.test (:access-token "preferred"))))
        (settings (list :sync nil :type "GET")))
    (cl-letf (((symbol-function 'oauth2-refresh-access)
               (lambda (token host)
                 (should (eq token original))
                 (should (equal host "api.example.test"))
                 refreshed))
              ((symbol-function 'request)
               (lambda (_url &rest args)
                 (should (eq (plist-get args :sync) t))
                 (should (equal (plist-get args :type) "GET"))
                 (plist-get args :headers))))
      (should (equal (apply #'oauth2-request-synchronously
                            original "https://API.example.test:8443/data" settings)
                     '(("Authorization" . "Bearer preferred")))))
    (should (equal settings '(:sync nil :type "GET")))))

(ert-deftest oauth2-request-rejects-owned-header-before-refresh ()
  (cl-letf (((symbol-function 'oauth2-refresh-access)
             #'oauth2-request-test-unexpected)
            ((symbol-function 'request) #'oauth2-request-test-unexpected))
    (dolist (name '("Authorization" "authorization" "aUtHoRiZaTiOn"))
      (should-error (oauth2-request nil oauth2-request-test-url
                      :headers (list (cons name "sample")))
                    :type 'oauth2-request-invalid-request))))

(ert-deftest oauth2-request-rejects-invalid-header-arguments ()
  (cl-letf (((symbol-function 'oauth2-refresh-access)
             #'oauth2-request-test-unexpected)
            ((symbol-function 'request) #'oauth2-request-test-unexpected))
    (dolist (args '((:headers)
                    (:headers nil :headers nil)
                    (:headers "not a list")
                    (:headers (("Accept" . "text/plain") . extra))
                    (:headers (("Invalid Name" . "value")))
                    (:headers (("Accept" . 42)))))
      (should-error (apply #'oauth2-request nil oauth2-request-test-url args)
                    :type 'oauth2-request-invalid-request))))

(ert-deftest oauth2-request-validates-initial-url-before-refresh ()
  (cl-letf (((symbol-function 'oauth2-refresh-access)
             #'oauth2-request-test-unexpected)
            ((symbol-function 'request) #'oauth2-request-test-unexpected))
    (dolist (url '(nil "/relative" "https:///no-host"
                   "ftp://api.example.test/file" "https://api.example.test/a b"))
      (should-error (oauth2-request nil url)
                    :type 'oauth2-request-invalid-request))))

(ert-deftest oauth2-request-require-https-is-opt-in ()
  (let ((oauth2-request-require-https t)
        (url "http://api.example.test/data")
        (token (make-oauth2-token :access-token "sample"))
        (calls 0))
    (cl-letf (((symbol-function 'oauth2-refresh-access)
               (lambda (token _host) (cl-incf calls) token))
              ((symbol-function 'request) (lambda (url &rest _) url)))
      (should-error (oauth2-request token url) :type 'oauth2-request-invalid-request)
      (should (= calls 0))
      (should (equal (oauth2-request token oauth2-request-test-url)
                     oauth2-request-test-url))
      (let ((oauth2-request-require-https nil))
        (should (equal (oauth2-request token url) url)))
      (should (= calls 2)))))

(ert-deftest oauth2-request-rejects-unusable-refresh-results ()
  (let ((old-token (make-oauth2-token :access-token "not-reused")))
    (cl-letf (((symbol-function 'request) #'oauth2-request-test-unexpected))
      (dolist (result (list nil 'unexpected (make-oauth2-token)
                            (make-oauth2-token :access-token 42)
                            (make-oauth2-token :access-token "")
                            (make-oauth2-token :access-token "two words")))
        (cl-letf (((symbol-function 'oauth2-refresh-access)
                   (lambda (&rest _) result)))
          (should-error (oauth2-request old-token oauth2-request-test-url)
                        :type 'oauth2-request-token-error))))))

(ert-deftest oauth2-request-does-not-fallback-from-host-cache ()
  (cl-letf (((symbol-function 'oauth2-refresh-access) (lambda (token _) token))
            ((symbol-function 'request) #'oauth2-request-test-unexpected))
    (dolist (cache '((other.example.test (:access-token "for-other-host"))
                     (api.example.test (:access-token nil))))
      (should-error (oauth2-request
                     (make-oauth2-token :request-cache cache :access-token "old")
                     oauth2-request-test-url)
                    :type 'oauth2-request-token-error))))

(ert-deftest oauth2-request-rejects-invalid-token-object-before-refresh ()
  (let ((calls 0))
    (cl-letf (((symbol-function 'oauth2-refresh-access)
               (lambda (token _host) (cl-incf calls) token))
              ((symbol-function 'request) #'oauth2-request-test-unexpected))
      (should-error (oauth2-request :not-a-token oauth2-request-test-url)
                    :type 'oauth2-request-token-error)
      (should (= calls 0)))))

(ert-deftest oauth2-request-reports-refresh-errors-without-provider-data ()
  (cl-letf (((symbol-function 'oauth2-refresh-access)
             (lambda (&rest _) (error "Synthetic provider diagnostic")))
            ((symbol-function 'request) #'oauth2-request-test-unexpected))
    (let* ((token (make-oauth2-token))
           (failure (should-error (oauth2-request token oauth2-request-test-url)
                                  :type 'oauth2-request-error)))
      (should (eq (car failure) 'oauth2-request-token-error))
      (should (equal (cdr failure) '("OAuth2 refresh failed")))
      (should (memq 'user-error (get (car failure) 'error-conditions))))))

(ert-deftest oauth2-request-preserves-request-errors ()
  (cl-letf (((symbol-function 'oauth2-refresh-access) (lambda (token _) token))
            ((symbol-function 'request)
             (lambda (&rest _) (error "API dispatch failed"))))
    (let* ((token (make-oauth2-token :access-token "sample"))
           (failure (should-error (oauth2-request token oauth2-request-test-url))))
      (should (equal failure '(error "API dispatch failed"))))))

(ert-deftest oauth2-request-integrates-with-oauth2-refresh ()
  "Exercise the installed `oauth2-refresh-access' without network or GnuPG."
  (let* ((directory (make-temp-file "oauth2-request-test" t))
         (oauth2-token-file (expand-file-name "oauth2.plstore" directory))
         (endpoint-calls 0)
         endpoint-response)
    (unwind-protect
        (cl-letf (((symbol-function 'oauth2-make-access-request)
                   (lambda (url _data)
                     (should (equal url "https://login.example.test/token"))
                     (cl-incf endpoint-calls)
                     endpoint-response))
                  ((symbol-function 'plstore-save) #'ignore)
                  ((symbol-function 'request)
                   (lambda (_url &rest args) (plist-get args :headers))))
          (cl-flet ((token (timestamp)
                      (make-oauth2-token
                       :plstore-id "sample" :client-id "client"
                       :client-secret "secret" :refresh-token "refresh"
                       :token-url "https://login.example.test/token"
                       :access-token "legacy-slot"
                       :access-response (list (cons 'expires_in 3600))
                       :request-cache
                       (list 'api.example.test
                             (list :access-token "cached"
                                   :request-timestamp timestamp)))))
            ;; An unexpired host entry needs no token endpoint request.
            (should (equal (oauth2-request (token (time-convert nil 'integer))
                               oauth2-request-test-url)
                           '(("Authorization" . "Bearer cached"))))
            (should (= endpoint-calls 0))
            ;; An expired host entry is renewed once, then reused.
            (setq endpoint-response '((access_token . "renewed")))
            (let ((expired (token 0)))
              (dotimes (_ 2)
                (should (equal (oauth2-request expired oauth2-request-test-url)
                               '(("Authorization" . "Bearer renewed")))))
              (should (= endpoint-calls 1)))
            ;; A rejected refresh never dispatches the expired token.
            (cl-letf (((symbol-function 'request)
                       #'oauth2-request-test-unexpected))
              (dolist (reason '("invalid_grant" "temporarily_unavailable"))
                (setq endpoint-response (list (cons 'error reason)))
                (should-error (oauth2-request (token 0) oauth2-request-test-url)
                              :type 'oauth2-request-token-error)))
            (should (= endpoint-calls 3))))
      (delete-directory directory t))))

;;; oauth2-request-tests.el ends here
