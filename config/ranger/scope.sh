#!/usr/bin/env sh
# ranger supports enhanced previews.  If the option "use_preview_script"
# is set to True and this file exists, this script will be called and its
# output is displayed in ranger.  ANSI color codes are supported.

# NOTES: This script is considered a configuration file.  If you upgrade
# ranger, it will be left untouched. (You must update it yourself.)
# Also, ranger disables STDIN here, so interactive scripts won't work properly

# Meanings of exit codes:
# code | meaning    | action of ranger
# -----+------------+-------------------------------------------
# 0    | success    | success. display stdout as preview
# 1    | no preview | failure. display no preview at all
# 2    | plain text | display the plain content of the file
# 3    | fix width  | success. Don't reload when width changes
# 4    | fix height | success. Don't reload when height changes
# 5    | fix both   | success. Don't ever reload
# 6    | image      | success. display the image $cached points to as an image preview
# 7    | image      | success. display the file directly as an image

# Meaningful aliases for arguments:
path="$1"            # Full path of the selected file
width="$2"           # Width of the preview pane (number of fitting characters)
height="$3"          # Height of the preview pane (number of fitting characters)
cached="$4"          # Path that should be used to cache image previews
preview_images="$5"  # "True" if image previews are enabled, "False" otherwise.

maxln=200    # Stop after $maxln lines.  Can be used like ls | head -n $maxln
maxsize=$((5 * 1024 * 1024))  # Don't try to syntax highlight files larger than $maxsize bytes

# Find out something about the file:
mimetype=$(xdg-mime query filetype "$path")
default_mimetype="$(file --mime-type -Lb "$path")"
extension=$(/bin/echo "${path##*.}" | awk '{print tolower($0)}')
default_size="1920x1080"

# Functions:
# runs a command and saves its output into $output.  Useful if you need
# the return value AND want to use the output in a pipe
try() { output="$(eval '"$@"')"; }

# writes the output of the previously used "try" command
dump() { /bin/echo "$output"; }

# a common post-processing function used after most commands
trim() { head -n "$maxln"; }

# wraps highlight to treat exit code 141 (killed by SIGPIPE) as success
safepipe() { "$@"; test $? = 0 -o $? = 141; }

is_ssh_session() {                                                        
    [[ -n "${SSH_CONNECTION:-}" || -n "${SSH_CLIENT:-}" ]]                  
}

# Image previews, if enabled in ranger.
if [ "$preview_images" = "True" ] && ! is_ssh_session; then
    case "$mimetype" in
        ## Font
        application/font*|application/*opentype)
            preview_png="/tmp/$(basename "${cached%.*}").png"
            if fontimage -o "${preview_png}" \
                         --pixelsize "120" \
                         --fontname \
                         --pixelsize "80" \
                         --text "  ABCDEFGHIJKLMNOPQRSTUVWXYZ  " \
                         --text "  abcdefghijklmnopqrstuvwxyz  " \
                         --text "  0123456789.:,;(*!?') ff fl fi ffi ffl  " \
                         --text "  The quick brown fox jumps over the lazy dog.  " \
                         "${path}";
            then
                convert -- "${preview_png}" "${cached}" \
                    && rm "${preview_png}" \
                    && exit 6
            else
                exit 1
            fi
            ;;
        model/*) # preview in f3d
            f3d --config=thumbnail --load-plugins=native --color=0.36,0.50,0.67 --background-color=0.18,0.20,0.25 --verbose=quiet --output="$cached" "$path" && exit 6 || exit 1 ;;
        application/x-extension-fcstd)
            unzip -p "$path" thumbnails/Thumbnail.png > "$cached" && exit 6 || exit 1 ;;
        image/x-fuji-raf)
           exiftool "$path" -previewimage -b  > "$cached" && exit 6 || exit 1 ;;
        image/svg+xml|image/svg)
           rsvg-convert --background-color=white --keep-aspect-ratio --width "${default_size%x*}" "${path}" -o "${cached}.png" \
               && mv "${cached}.png" "${cached}" \
               && exit 6
           exit 1;;
        # pip install matplotlib cartopy
        application/vnd.garmin.tcx+xml)
            python3 -c "import lxml.etree as ET, matplotlib.pyplot as plt, cartopy.crs as ccrs, cartopy.io.img_tiles as cimgt; tree=ET.parse('$path'); ns={'tcx':'http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2'}; lats,lons=[],[]; [lats.append(float(p.text)) or lons.append(float(p.getnext().text)) for p in tree.xpath('//tcx:Trackpoint/tcx:Position/tcx:LatitudeDegrees',namespaces=ns)]; t=cimgt.OSM(); ax=plt.axes(projection=t.crs); ax.add_image(t,13); pad=0.001; ax.set_extent([min(lons)-pad,max(lons)+pad,min(lats)-pad,max(lats)+pad],crs=ccrs.Geodetic()); ax.plot(lons,lats,transform=ccrs.Geodetic(),color='red',linewidth=2); plt.savefig('$cached.png',dpi=200,bbox_inches='tight')" && \
                mv "$cached.png" "$cached" && \
                exit 6 || exit 1 ;;
        # pip install fitparse matplotlib cartopy
        application/vnd.ant.fit)
                python3 -c "import fitparse, matplotlib.pyplot as plt, cartopy.crs as ccrs, cartopy.io.img_tiles as cimgt; f=fitparse.FitFile('$path'); lats,lons=[],[]; [lats.append(r.get_value('position_lat')*(180.0/2**31)) or lons.append(r.get_value('position_long')*(180.0/2**31)) for r in f.get_messages('record') if r.get_value('position_lat') is not None and r.get_value('position_long') is not None]; t=cimgt.OSM(); ax=plt.axes(projection=t.crs); ax.add_image(t,13); pad=0.001; ax.set_extent([min(lons)-pad,max(lons)+pad,min(lats)-pad,max(lats)+pad],crs=ccrs.Geodetic()); ax.plot(lons,lats,transform=ccrs.Geodetic(),color='red',linewidth=2); plt.savefig('$cached.png',dpi=200,bbox_inches='tight')" && \
                mv "$cached.png" "$cached" && \
                exit 6 || exit 1 ;;
        # pip install gpxpy matplotlib cartopy
        application/gpx+xml)
            python3 -c "import gpxpy, matplotlib.pyplot as plt, cartopy.crs as ccrs, cartopy.io.img_tiles as cimgt; g=gpxpy.parse(open('$path')); lats,lons=[],[]; [lats.append(p.latitude) or lons.append(p.longitude) for t in g.tracks for s in t.segments for p in s.points]; t=cimgt.OSM(); ax=plt.axes(projection=t.crs); ax.add_image(t,13); pad=0.001; ax.set_extent([min(lons)-pad,max(lons)+pad,min(lats)-pad,max(lats)+pad],crs=ccrs.Geodetic()); ax.plot(lons,lats,transform=ccrs.Geodetic(),color='red',linewidth=2); plt.savefig('$cached.png',dpi=200,bbox_inches='tight')" && \
                mv "$cached.png" "$cached" && \
                exit 6 || exit 1 ;;
        text/x.gcode)
            if [[ "$default_mimetype" == "application/zip" ]]; then
                unzip -p "$path" Metadata/thumbnail.png > "$cached" && exit 6 || exit 1
            fi ;;
        application/x-openscad)
            openscad  "${path}" -o "${cached}.png" \
                && mv "${cached}.png" "${cached}" \
                && exit 6 || exit 1 ;;
        ## PDF
        application/pdf)
            pdftoppm -f 1 -l 1 \
                    -scale-to-x "${default_size%x*}" \
                    -scale-to-y -1 \
                    -singlefile \
                    -jpeg -tiffcompression jpeg \
                    -- "${path}" "${cached%.*}" \
                && exit 6 || exit 1;;
        application/wps-office.pptx|application/vnd.ms-powerpoint|application/vnd.ms-powerpoint.*|application/vnd.openxmlformats-officedocument.presentationml.presentation|application/vnd.openxmlformats-officedocument.presentationml.presentation.*)
            if [ -z "$(command -v soffice)" ]; then
                printf "LibreOffice is not installed.\nPlease install it to enable PPTX previews." | trim && exit 3
            fi
            tmpdir="$(mktemp -d)"
            pdf_path="${tmpdir}/$(basename "${path%.*}").pdf"
            soffice --headless --convert-to pdf --outdir "${tmpdir}" "${path}" >/dev/null 2>&1 \
                && pdftoppm -f 1 -l 3 \
                    -scale-to-x "${default_size%x*}" \
                    -jpeg -tiffcompression jpeg \
                    -- "${pdf_path}" "${cached%.*}" \
                && magick convert "${cached%.*}-1.jpg" "${cached%.*}-2.jpg" "${cached%.*}-3.jpg" -gravity center -background none -append "${cached}" \
                && rm -rf "${tmpdir}" \
                && exit 6
            rm -rf "${tmpdir}"
            exit 1;;
        # Image previews for image files. w3mimgdisplay will be called for all
        # image files (unless overriden as above), but might fail for
        # unsupported types.
        image/*)
            #local orientation
            #local rotation
            #orientation="$( identify -format '%[EXIF:Orientation]\n' -- "${path}" )"
            #rotation="0"
            ### If orientation data is present and the image actually
            ### needs rotating ("1" means no rotation)...
            #case "$orientation" in
            #    3|4) rotation="180" ;;
            #    5|6) rotation="90" ;;
            #    7|8) rotation="270" ;;
            #esac

            #if [ "$rotation" != "0" ]; then
            #    echo "$cached" > ~/img
            #    ## ...auto-rotate the image according to the EXIF data.
            #    magick -- "${path}" -rotate "$rotation" "${cached}"
            #    exit 6
            #fi
            exit 7 ;;
        # Image preview for video
        audio/*)
            # Get embedded thumbnail
            ffmpeg -i "${path}" -map 0:v -map -0:V -c copy "${cached}" && exit 6;;
        video/*)
            # Get embedded thumbnail
            ffmpeg -i "${path}" -map 0:v -map -0:V -c copy "${cached}" && exit 6
            # Get frame 10% into video
            ffmpegthumbnailer -i "${path}" -o "${cached}" -s 0 && exit 6
            exit 1;;
    esac

    case "$extension" in
        fcbak)
            unzip -p "$path" thumbnails/Thumbnail.png > "$cached" && exit 6 || exit 1 ;;
        exe)
            wrestool -x -t 14 "$path" -o "$cached"
            if [ -e "$cached" ]; then
                exit 6
            fi ;;
    esac
fi

case "$extension" in
    # Archive extensions:
    a|ace|alz|arc|arj|bz|bz2|cab|cpio|deb|gz|jar|lha|lz|lzh|lzma|lzo|\
    rpm|rz|t7z|tar|tbz|tbz2|tgz|tlz|txz|tZ|tzo|war|xpi|xz|Z|zip)
        als "$path" | trim && exit 3
        acat -l "$path" | trim && exit 3
        bsdtar -lf "$path" | trim && exit 3
        exit 1;;
    rar)
        # avoid password prompt by providing empty password
        try unrar -p- lt "$path" && { dump | trim; exit 0; } || exit 1;;
    7z)
        # avoid password prompt by providing empty password
        try 7z -p l "$path" && { dump | trim; exit 0; } || exit 1;;
    # PDF documents:
    pdf)
        try pdftotext -l 10 -nopgbrk -q "$path" - && \
            { dump | trim | fmt -s -w $width; exit 0; } || exit 1;;
    json)
        safepipe jq --color-output . "$path" | trim && exit 5;;
    # X.509 certificates, CSRs and keys (PEM or DER):
    crt|cer|pem|der|csr|key|pub|p10|p12|pfx)
        command -v openssl >/dev/null || exit 1
        # pick DER input form for binary extensions, PEM otherwise
        case "$extension" in
            der|p10) form="DER" ;;
            *)       form="PEM" ;;
        esac
        case "$extension" in
            csr|p10)  openssl req  -in "$path" -inform "$form" -noout -text 2>/dev/null \
                          && { dump | trim; exit 5; } ;;
            key)      openssl pkey -in "$path" -noout -text 2>/dev/null \
                          && { dump | trim; exit 5; } ;;
            pub)      openssl pkey -in "$path" -pubin -noout -text 2>/dev/null \
                          && { dump | trim; exit 5; } ;;
            p12|pfx)  openssl pkcs12 -in "$path" -info -nokeys -passin pass: 2>/dev/null \
                          && { dump | trim; exit 5; } ;;
        esac
        # default: treat as an X.509 certificate; try the chosen form then the other
        openssl x509 -in "$path" -inform "$form" -noout -text 2>/dev/null \
            && { dump | trim; exit 5; }
        openssl x509 -in "$path" -inform DER -noout -text 2>/dev/null \
            && { dump | trim; exit 5; }
        exit 1;;
   # BitTorrent Files
    torrent)
        try transmission-show "$path" && { dump | trim; exit 5; } || exit 1;;
    # ODT Files
    # yay -S odt2txt
    odt|ods|odp|sxw)
        try odt2txt "$path" && { dump | trim; exit 5; } || exit 1;;
    ppt|pptx)
        tmpdir="$(mktemp -d)"
        pdf_path="${tmpdir}/$(basename "${path%.*}").pdf"
        soffice --headless --convert-to pdf --outdir "${tmpdir}" "${path}" >/dev/null 2>&1 \
            && pdftotext -l 10 -nopgbrk -q "${pdf_path}" - \
            && rm -rf "${tmpdir}" \
            && exit 5
        rm -rf "${tmpdir}"
        exit 1;;
    # Lightroom presets
    dcp)
        try exiftool "$path" && { dump | trim; exit 5; } || exit 1;;
    md|mdc|markdown|mkd|mkdn|mdwn|mdown)
        if command -v mdterm >/dev/null; then
            try safepipe mdterm --no-color -w "${width}" "${path}" && { dump | trim; exit 5; }
            exit 2
        fi ;;
    # HTML Pages:
    htm|html|xhtml)
        try w3m    -dump "$path" && { dump | trim | fmt -s -w $width; exit 4; }
        try lynx   -dump "$path" && { dump | trim | fmt -s -w $width; exit 4; }
        try elinks -dump "$path" && { dump | trim | fmt -s -w $width; exit 4; }
        ;; # fall back to highlight/cat if the text browsers fail
esac

case "$mimetype" in
    ## RTF and DOC
    text/rtf|*msword|*/wps-office.doc?)
        ## Preview as text conversion
        ## note: catdoc does not always work for .doc files
        ## catdoc: http://www.wagner.pp.ru/~vitus/software/catdoc/
        try catdoc --  "$path" && { dump | trim | fmt -s -w $width; exit 5; }
        try wps2txt "$path" && { dump | trim | fmt -s -w $width; exit 5; }
        try docx2txt "$path" - && { dump | trim | fmt -s -w $width; exit 5; }
        ;;
    */wps-office.xls)
        ## Preview as text conversion
        ## note: catdoc does not always work for .doc files
        ## catdoc: http://www.wagner.pp.ru/~vitus/software/catdoc/
        xls2csv "${path}" | head -n $maxln && exit 5
        exit 1;;
    */wps-office.xlsx)
        ## Preview as text conversion
        # python-xlsx2csv
        xlsx2csv "${path}" | head -n $maxln && exit 5
        exit 1;;
    application/vnd.efi.*)
        iso-info -i "${path}" && exit 5
        exit 1;;
    application/vnd.sqlite3)
        sqlite3 "${path}" '.schema' | highlight --syntax=sql --out-format=ansi && exit 5
        exit 1;;
    ## DOCX, ePub, FB2 (using markdown)
    ## You might want to remove "|epub" and/or "|fb2" below if you have
    ## uncommented other methods to preview those formats
    *wordprocessingml.document|*/epub+zip|*/x-fictionbook+xml)
        ## Preview as markdown conversion
        docx2txt "$path" - | trim && exit 5
        pandoc -s -t markdown -- "${path}" && exit 5
        exit 1;;
    application/x-executable|application/x-pie-executable|application/x-sharedlib)
        readelf -WCa "${path}" && exit 5
        exit 1;;
    text/*|application/*)
        if [[ "$default_mimetype" =~ .*/xml ]]; then
            cat "$path" | xmllint - --format --output - && { dump | trim; exit 5; }
            exit 1
        elif [[ "$mimetype" = "text/x-log" ]] ||
            [[ "$mimetype" = "application/x-mswinurl" ]]; then
            head -n "$maxln" "$path" && { dump | trim; exit 5; }
        elif [[ "$default_mimetype" =~ text/.* ]] || 
            [[ "$mimetype" =~ text/.* ]] ||
            [[ "$extension" =~ tsx ]] ||
            [[ "$mimetype" = "application/x-wine-extension-ini" ]]; then
            # check file size, don't try to syntax highlight huge files
            if [ "$(stat -c%s "$path")" -gt "$maxsize" ]; then
                head -n "$maxln" "$path" && { dump | trim; exit 5; }
                exit 1
            fi

            pygmentize_format=terminal
            highlight_format=ansi
            safepipe highlight --out-format=${highlight_format} "$path" && { dump | trim; exit 5; }
            safepipe pygmentize -f ${pygmentize_format} "$path" && { dump | trim; exit 5; }
            exit 2
        fi ;;
    # Ascii-previews of images:
    image/*)
        img2txt --gamma=0.6 --width="$width" "$path" && exit 4 || exit 1;;
    # Display information about media files:
    video/*|audio/*)
        mediainfo "${path}" | trim && exit 5
        exiftool "${path}" | trim && exit 5
        exit 1;;
esac

# If everytihng else failed print some useful information about the file:
echo '----- File Type Classification -----' && \
    echo -n "Description: " && file --dereference --brief -- "${path}" && \
    echo "MIME type: ${mimetype}(${default_mimetype})" && \
    echo "Extension: ${extension}" && \
    exit 0
