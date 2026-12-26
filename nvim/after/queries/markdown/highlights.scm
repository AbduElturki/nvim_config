; extends

; Hide the # of headings, and the space after it
([
  (atx_h1_marker)
  (atx_h2_marker)
  (atx_h3_marker)
  (atx_h4_marker)
  (atx_h5_marker)
  (atx_h6_marker)
] @conceal
  (#offset! @conceal 0 0 0 1)
  (#set! conceal ""))
