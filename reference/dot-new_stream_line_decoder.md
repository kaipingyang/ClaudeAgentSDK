# Create a chunked decoder for newline-delimited subprocess output

Partial lines stay as separate chunks and are collapsed only once, when
a newline completes the frame. This avoids repeatedly copying the full
partial line when a large stream-json frame arrives across many process
reads.

## Usage

``` r
.new_stream_line_decoder()
```
