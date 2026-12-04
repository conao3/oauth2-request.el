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

(require 'gv)
(require 'oauth2)
(require 'request)
(require 'url-parse)

(defgroup oauth2-request nil
  "OAuth2 `request' package interface."
  :group 'convenience
  :link '(url-link :tag "Github" "https://github.com/conao3/oauth2-request.el"))

;; Included at Emacs-27.2
(defalias 'oauth2-request-plist-get #'plist-get)
(gv-define-expander oauth2-request-plist-get
  (lambda (do plist prop)
    (macroexp-let2 macroexp-copyable-p key prop
      (gv-letplace (getter setter) plist
        (macroexp-let2 nil p `(cdr (plist-member ,getter ,key))
          (funcall do
                   `(car ,p)
                   (lambda (val)
                     `(if ,p
                          (setcar ,p ,val)
                        ,(funcall setter `(cons ,key (cons ,val ,getter)))))))))))

;;;###autoload
(defun oauth2-request (token url &rest args)
  "Send an OAuth2-authenticated `request' to URL using TOKEN.
TOKEN is an `oauth2-token'.  ARGS are keyword arguments to `request',
except that the :headers alist cannot include Authorization.
Signal a user error if no usable access token can be obtained.
Return the response object from `request'."
  (declare (indent 2))
  (let ((headers (oauth2-request-plist-get args :headers))
        (host (url-host (url-generic-parse-url url))))
    (when (assoc-string "Authorization" headers t)
      (user-error "Do not supply an Authorization header"))
    (unless host
      (user-error "The request URL must include a host"))
    (let* ((oauth2-debug nil)
           (refreshed (oauth2-refresh-access token host))
           (access-token
            (when refreshed
              ;; The access-token slot may refer to a different host.
              (or (plist-get
                   (plist-get (oauth2-token-request-cache refreshed) (intern host))
                   :access-token)
                  (oauth2-token-access-token refreshed)))))
      (unless (and (stringp access-token)
                   (string-match-p "\\`[A-Za-z0-9._~+/-]+=*\\'" access-token))
        (user-error "OAuth2 did not provide a usable access token"))
      (setf (oauth2-request-plist-get args :headers)
            (cons (cons "Authorization" (concat "Bearer " access-token))
                  headers))
      ;; The curl backend can log the complete Authorization header.
      (let ((request-log-level -1)
            (request-message-level -1))
        (apply #'request url args)))))

;;;###autoload
(defun oauth2-request-synchronously (token url &rest args)
  "Send a synchronous OAuth2 request to URL using TOKEN.
See `oauth2-request' for the supported keyword arguments ARGS."
  (setf (oauth2-request-plist-get args :sync) t)
  (apply #'oauth2-request token url args))

(provide 'oauth2-request)

;;; oauth2-request.el ends here
