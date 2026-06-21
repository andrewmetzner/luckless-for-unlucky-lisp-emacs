;;; site-export.el — unluckylisp-v2 site builder
;;; Usage:
;;;   emacs --batch -l site-export.el --eval "(site-export)"
;;;   emacs --batch -l site-export.el --eval "(site-export-catswithsicp)"
;;;
;;; Directory layout expected (relative to this file):
;;;   pages/          — org source files for main site pages
;;;   posts/          — org source files for blog posts (used by gikoru.el)
;;;   static/         — CSS, images, favicon  (Makefile rsyncs these to out/)
;;;   merge/site/     — head.org, header.org, footer.org templates
;;;   out/            — generated HTML output (all targets write here)
;;;
;;; catswithsicp is a special page: its index.org is auto-generated from
;;; pages/catswithsicp/image/*.{jpg,png,webp} then exported to HTML + Atom.

(require 'org)

(setq org-html-postamble nil)
(setq org-html-preamble  nil)

;;; ── Paths ───────────────────────────────────────────────────────────────────

(defvar site-base-dir
  (file-truename (file-name-directory (or load-file-name buffer-file-name)))
  "Root of unluckylisp-v2 (where this file lives).")

(defvar site-pages-dir
  (expand-file-name "pages/" site-base-dir))

(defvar site-out-dir
  (expand-file-name "out/" site-base-dir))

(defvar site-merge-dir
  (expand-file-name "merge/site/" site-base-dir))

;;; ── Template helpers ────────────────────────────────────────────────────────

(defun site--css-version ()
  "Return 8-char MD5 of static/css/style.css for cache-busting."
  (let ((css (expand-file-name "static/css/style.css" site-base-dir)))
    (if (file-exists-p css)
        (substring (secure-hash 'md5 (with-temp-buffer
                                       (insert-file-contents-literally css)
                                       (buffer-string))) 0 8)
      "1")))

(defun site--read-template (filename)
  "Return merge/site/FILENAME as a string, with %CSS_VER% substituted."
  (let ((raw (with-temp-buffer
               (insert-file-contents (expand-file-name filename site-merge-dir))
               (buffer-string))))
    (replace-regexp-in-string "%CSS_VER%" (site--css-version) raw t t)))

;;; ── Metadata extraction ─────────────────────────────────────────────────────

(defun site--extract-title (file)
  "Return #+TITLE: value from FILE, or the filename base."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (if (re-search-forward "^#\\+TITLE:[ \t]*\\(.+\\)" nil t)
        (string-trim (match-string-no-properties 1))
      (file-name-base file))))

;;; ── Boilerplate stripping ───────────────────────────────────────────────────

(defun site--strip-boilerplate (content)
  "Remove #+HTML_HEAD: and #+LANGUAGE: lines (provided by head.org template).
#+OPTIONS: lines are kept so toc:nil, num:nil etc. remain in effect."
  (with-temp-buffer
    (insert content)
    (goto-char (point-min))
    (while (re-search-forward "^#\\+HTML_HEAD:.*\n" nil t)
      (replace-match ""))
    (goto-char (point-min))
    (while (re-search-forward "^#\\+LANGUAGE:.*\n" nil t)
      (replace-match ""))
    (buffer-string)))

;;; ── Merge ───────────────────────────────────────────────────────────────────

(defun site--postamble-info ()
  "Return the postamble string: export date + Emacs + Org version links."
  (format "Last modified: %s<br><a href=\"https://www.gnu.org/software/emacs/\">Emacs</a> %s (<a href=\"https://orgmode.org\">Org</a> mode %s)"
          (format-time-string "%Y-%m-%d %a %H:%M")
          emacs-version
          (org-version)))

(defun site--merge (body page-title)
  "Combine head.org + header.org + BODY + footer.org.
%TITLE% in head.org is replaced with PAGE-TITLE.
%POSTAMBLE_INFO% in footer.org is replaced with date + version info."
  (let* ((head   (replace-regexp-in-string
                  "%TITLE%" (regexp-quote page-title)
                  (site--read-template "head.org") t t))
         (header (site--read-template "header.org"))
         (footer (replace-regexp-in-string
                  "%POSTAMBLE_INFO%" (site--postamble-info)
                  (site--read-template "footer.org") t t)))
    (concat head "\n" header "\n" body "\n" footer)))

;;; ── Single page export ──────────────────────────────────────────────────────

(defun site--export-file (src-org out-html)
  "Export SRC-ORG → OUT-HTML using merge/site/ templates."
  (let* ((title    (site--extract-title src-org))
         (raw      (with-temp-buffer
                     (insert-file-contents src-org)
                     (buffer-string)))
         (body     (site--strip-boilerplate raw))
         (merged   (site--merge body title))
         (tmp-dir  (file-name-directory out-html))
         (tmp-base (concat (file-name-base src-org) "--tmp"))
         (tmp-org  (expand-file-name (concat tmp-base ".org")  tmp-dir))
         (tmp-html (expand-file-name (concat tmp-base ".html") tmp-dir)))
    (make-directory tmp-dir t)
    (message "  page  %s" (file-relative-name src-org site-base-dir))
    (with-temp-file tmp-org (insert merged))
    (unwind-protect
        (with-current-buffer (find-file-noselect tmp-org)
          (org-html-export-to-html nil nil nil t)   ; body-only
          (kill-buffer))
      (when (file-exists-p tmp-org) (delete-file tmp-org)))
    (when (file-exists-p tmp-html)
      (rename-file tmp-html out-html t))))

;;; ── Main site export ────────────────────────────────────────────────────────

(defun site-export ()
  "Export all pages/ .org files to out/ using merge/site/ templates.
Mirrors the pages/ directory structure under out/.
Skips catswithsicp/ (use site-export-catswithsicp for that)."
  (interactive)
  (let ((org-files (directory-files-recursively site-pages-dir "\\.org$")))
    (dolist (src org-files)
      (unless (or (string-match-p "/catswithsicp/" src)
                  (string-match-p "~$" src)
                  (string-match-p "--tmp\\.org$" src))
        (let* ((rel     (file-relative-name src site-pages-dir))
               (out     (expand-file-name
                         (concat (file-name-sans-extension rel) ".html")
                         site-out-dir)))
          (site--export-file src out))))
    (message "  done")))

;;; ── catswithsicp builder ────────────────────────────────────────────────────

(defun site-export-catswithsicp ()
  "Auto-build catswithsicp/index.html + index.atom from pages/catswithsicp/image/*.
Images are sorted newest-first and embedded as <img> tags."
  (interactive)
  (let* ((img-dir  (expand-file-name "pages/catswithsicp/image/" site-base-dir))
         (out-dir  (expand-file-name "catswithsicp/" site-out-dir))
         (out-html (expand-file-name "index.html" out-dir))
         (out-atom (expand-file-name "index.atom" out-dir))
         (out-imgs (expand-file-name "image/"     out-dir))
         (images   (when (file-directory-p img-dir)
                     (sort (directory-files img-dir nil
                                            "\\.\\(jpg\\|jpeg\\|png\\|webp\\|gif\\)$"
                                            t)
                           (lambda (a b)
                             (time-less-p
                              (file-attribute-modification-time (file-attributes (expand-file-name b img-dir)))
                              (file-attribute-modification-time (file-attributes (expand-file-name a img-dir)))))))))
    (message "  catswithsicp  (%d images)" (length images))
    (make-directory out-dir  t)
    (make-directory out-imgs t)
    ;; Copy images to out/
    (dolist (img images)
      (copy-file (expand-file-name img img-dir)
                 (expand-file-name img out-imgs) t))
    ;; Build body content string
    (let* ((img-tags (mapconcat
                      (lambda (img)
                        (format "<img src=\"/catswithsicp/image/%s\">" img))
                      images "\n"))
           (body (concat
                  "#+TITLE: cats with sicp\n\n"
                  "#+BEGIN_EXPORT html\n"
                  "<div class=\"pixel-frame\">\n"
                  "<header class=\"main-header\">\n"
                  "  <a href=\"/\" class=\"header-logo\"></a>\n"
                  "</header>\n"
                  "<h2>CATS WITH SICP</h2>\n"
                  "<div class=\"outline-text-2\">"
                  (make-string 20 ?  ) ; spacing filler
                  "CATS WITH SICP CATS WITH SICP CATS WITH SICP"
                  "</div><br>\n"
                  img-tags "\n"
                  "#+END_EXPORT\n"))
           (merged (site--merge body "cats with sicp")))
      ;; Export HTML
      (let* ((tmp-org  (expand-file-name "catswithsicp--tmp.org"  out-dir))
             (tmp-html (expand-file-name "catswithsicp--tmp.html" out-dir)))
        (with-temp-file tmp-org (insert merged))
        (unwind-protect
            (with-current-buffer (find-file-noselect tmp-org)
              (org-html-export-to-html nil nil nil t)
              (kill-buffer))
          (when (file-exists-p tmp-org) (delete-file tmp-org)))
        (when (file-exists-p tmp-html)
          (rename-file tmp-html out-html t))))
    ;; Generate Atom feed
    (with-temp-file out-atom
      (insert "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n")
      (insert "<feed xmlns=\"http://www.w3.org/2005/Atom\">\n")
      (insert "  <title>cats with sicp</title>\n")
      (insert "  <link href=\"https://unluckylisp.com/catswithsicp/\"/>\n")
      (insert (format "  <updated>%s</updated>\n"
                      (format-time-string "%Y-%m-%dT%H:%M:%SZ" nil t)))
      (dolist (img (seq-take images 15))
        (let ((mtime (format-time-string
                      "%Y-%m-%dT%H:%M:%SZ"
                      (file-attribute-modification-time
                       (file-attributes (expand-file-name img img-dir)))
                      t)))
          (insert "  <entry>\n")
          (insert (format "    <title>%s</title>\n" img))
          (insert (format "    <link href=\"https://unluckylisp.com/catswithsicp/image/%s\"/>\n" img))
          (insert (format "    <id>https://unluckylisp.com/catswithsicp/image/%s</id>\n" img))
          (insert (format "    <updated>%s</updated>\n" mtime))
          (insert (format "    <content type=\"html\"><![CDATA[<img src=\"https://unluckylisp.com/catswithsicp/image/%s\">]]></content>\n" img))
          (insert "  </entry>\n")))
      (insert "</feed>\n"))
    (message "  catswithsicp  done → %s" out-dir)))
