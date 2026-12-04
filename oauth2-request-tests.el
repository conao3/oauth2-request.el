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
(require 'cort)
(require 'oauth2-request)

(cort-deftest oauth2-request/headers
  '((:equal
     (let* ((headers '(("Accept" . "application/json")))
            (token (make-oauth2-token :access-token "initial"))
            (response (make-request-response))
            (callback #'ignore)
            (request-log-level 'trace)
            (request-message-level 'debug)
            (oauth2-debug 'trivia)
            dispatched)
       (cl-letf (((symbol-function 'oauth2-refresh-access)
                  (lambda (given host)
                    (unless (and (eq given token)
                                 (equal host "api.example.test")
                                 (null oauth2-debug))
                      (error "Unexpected refresh arguments"))
                    token))
                 ((symbol-function 'request)
                  (lambda (url &rest settings)
                    (setq dispatched
                          (list url (plist-get settings :headers)
                                (eq (plist-get settings :success) callback)
                                (plist-get settings :sync)
                                request-log-level request-message-level))
                    response)))
         (list (eq response
                   (oauth2-request token "https://api.example.test/data"
                     :headers headers :success callback))
               dispatched headers request-log-level request-message-level oauth2-debug)))
     '(t ("https://api.example.test/data"
          (("Authorization" . "Bearer initial")
           ("Accept" . "application/json"))
          t nil -1 -1)
         (("Accept" . "application/json")) trace debug trivia))
    (:equal
     (let ((token (make-oauth2-token
                   :access-token "other-host"
                   :request-cache
                   '(api.example.test (:access-token "refreshed")))))
       (cl-letf (((symbol-function 'oauth2-refresh-access)
                  (lambda (&rest _) token))
                 ((symbol-function 'request)
                  (lambda (_ &rest settings)
                    (list (plist-get settings :sync)
                          (plist-get settings :headers)))))
         (oauth2-request-synchronously token "https://api.example.test"
                                       :sync nil)))
     '(t (("Authorization" . "Bearer refreshed"))))))

(cort-deftest oauth2-request/reject-authorization
  '((:equal
     (cl-letf (((symbol-function 'oauth2-refresh-access)
                (lambda (&rest _) (error "Refresh should not run"))))
       (mapcar
        (lambda (name)
          (condition-case err
              (oauth2-request nil "https://api.example.test"
                :headers (list (cons name nil)))
            (user-error (error-message-string err))))
        '("Authorization" "authorization" "aUtHoRiZaTiOn")))
     '("Do not supply an Authorization header"
       "Do not supply an Authorization header"
       "Do not supply an Authorization header"))))

(cort-deftest oauth2-request/reject-unusable-token
  '((:equal
     (let ((old-token (make-oauth2-token :access-token "stale")))
       (cl-letf (((symbol-function 'request)
                  (lambda (&rest _) (error "Request should not run"))))
         (mapcar
          (lambda (result)
            (cl-letf (((symbol-function 'oauth2-refresh-access)
                       (lambda (&rest _) result)))
              (condition-case err
                  (oauth2-request old-token "https://api.example.test")
                (user-error (error-message-string err)))))
          (list nil (make-oauth2-token)
                (make-oauth2-token :access-token "")
                (make-oauth2-token :access-token "demo\nX-Extra: value")))))
     (make-list 4 "OAuth2 did not provide a usable access token"))))

;;; oauth2-request-tests.el ends here
