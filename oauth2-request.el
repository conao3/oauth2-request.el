;;; oauth2-request.el --- OAuth2 request package interface  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 1.0.0
;; Keywords: convenience
;; Package-Requires: ((emacs "27.1") (oauth2 "0.18.4") (request "0.3.3"))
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

;; OAuth2 request package interface.

;; Sample usage:

;;   (setq token
;;         (let ((auth-url "https://login.example.com/authorize")
;;               (token-url "https://login.example.com/token")
;;               (client-id "YOUR_CLIENT_ID")
;;               (client-secret (getenv "OAUTH_CLIENT_SECRET"))
;;               (scope "read"))
;;           (oauth2-auth-and-store
;;            auth-url token-url scope client-id client-secret
;;            "https://app.example.com/callback" nil nil "api.example.com" t)))

;;   (oauth2-request token "https://api.example.com/endpoint"
;;     :success (lambda (&rest result)
;;                (message "%s" (plist-get result :data))))


;;; Code:

(require 'oauth2)
(require 'request)
(require 'url-parse)

(defgroup oauth2-request nil
  "OAuth2 `request' package interface."
  :group 'convenience
  :link '(url-link :tag "GitHub" "https://github.com/conao3/oauth2-request.el"))

(defcustom oauth2-request-require-https nil
  "When non-nil, require HTTPS for the initial API request URL.
The default permits HTTP for compatibility.  This option does not change
the redirect behavior of the selected `request' backend."
  :type 'boolean)

(define-error 'oauth2-request-error "OAuth2 request setup failed" 'user-error)
(define-error 'oauth2-request-invalid-request "Invalid OAuth2 request"
  'oauth2-request-error)
(define-error 'oauth2-request-token-error "OAuth2 access token unavailable"
  'oauth2-request-error)

(defun oauth2-request--headers (args)
  "Validate the keyword arguments ARGS and return their header alist."
  (let (seen headers)
    (while args
      (unless (and (keywordp (car args)) (consp (cdr args)))
        (signal 'oauth2-request-invalid-request '("Expected keyword/value pairs")))
      (when (eq (car args) :headers)
        (when seen
          (signal 'oauth2-request-invalid-request '("Supply :headers at most once")))
        (setq seen t headers (cadr args)))
      (setq args (cddr args)))
    (unless (proper-list-p headers)
      (signal 'oauth2-request-invalid-request '("Expected a header alist")))
    (let ((case-fold-search nil))
      (dolist (header headers)
        (unless (and (consp header)
                     (stringp (car header))
                     (string-match-p "\\`[!#$%&'*+.^_`|~0-9A-Za-z-]+\\'"
                                     (car header)))
          (signal 'oauth2-request-invalid-request '("Invalid HTTP header name")))
        (when (string-equal (downcase (car header)) "authorization")
          (signal 'oauth2-request-invalid-request
                  '("Do not supply an Authorization header")))
        (unless (and (stringp (cdr header))
                     (not (string-match-p "[\0\r\n]" (cdr header))))
          (signal 'oauth2-request-invalid-request '("Invalid HTTP header value")))))
    headers))

(defun oauth2-request--url-host (url)
  "Validate API endpoint URL and return its hostname."
  (let* ((parsed (and (stringp url)
                      (not (string-match-p "[[:space:][:cntrl:]]" url))
                      (url-generic-parse-url url)))
         (scheme (and parsed (url-type parsed)))
         (host (and parsed (url-host parsed))))
    (unless (and host (not (equal host ""))
                 (member scheme '("http" "https"))
                 (not (url-user parsed)))
      (signal 'oauth2-request-invalid-request
              '("Use an absolute HTTP(S) URL without user information")))
    (when (and oauth2-request-require-https (not (equal scheme "https")))
      (signal 'oauth2-request-invalid-request '("The request URL must use HTTPS")))
    host))

(defun oauth2-request--access-token (token host)
  "Return the refreshed Bearer access token from TOKEN for HOST."
  (unless (oauth2-token-p token)
    (signal 'oauth2-request-token-error '("Expected an oauth2-token")))
  (let ((access-token
         (condition-case nil
             (let* ((oauth2-debug nil)
                    (refreshed (oauth2-refresh-access token host)))
               (when (oauth2-token-p refreshed)
                 (let ((cache (oauth2-token-request-cache refreshed))
                       (key (intern-soft host)))
                   ;; A populated cache is per-host; the legacy slot may
                   ;; belong to another entry and cannot be used as a fallback.
                   (if cache
                       (and key (plist-get (plist-get cache key) :access-token))
                     (oauth2-token-access-token refreshed)))))
           ;; Provider and transport errors may include sensitive response data.
           (error (signal 'oauth2-request-token-error '("OAuth2 refresh failed")))))
        (case-fold-search nil))
    (unless (and (stringp access-token)
                 (string-match-p "\\`[A-Za-z0-9._~+/-]+=*\\'" access-token))
      (signal 'oauth2-request-token-error
              '("OAuth2 did not provide a usable access token")))
    access-token))

;;;###autoload
(defun oauth2-request (token url &rest args)
  "Send an OAuth2-authenticated `request' to URL using TOKEN.
TOKEN is an `oauth2-token'.  ARGS are keyword arguments to `request',
except that the :headers alist cannot include Authorization.
Signal an `oauth2-request-error' on invalid input or token acquisition
failure.  Return the response object from `request'."
  (declare (indent 2))
  (let* ((headers (oauth2-request--headers args))
         (host (oauth2-request--url-host url))
         (access-token (oauth2-request--access-token token host))
         (settings (plist-put (copy-sequence args) :headers
                              (cons (cons "Authorization"
                                          (concat "Bearer " access-token))
                                    headers)))
         ;; The curl backend can log the complete Authorization header.
         (request-log-level -1)
         (request-message-level -1))
    (apply #'request url settings)))

;;;###autoload
(defun oauth2-request-synchronously (token url &rest args)
  "Send a synchronous OAuth2 request to URL using TOKEN.
See `oauth2-request' for the supported keyword arguments ARGS."
  (apply #'oauth2-request token url :sync t args))

(provide 'oauth2-request)

;;; oauth2-request.el ends here
