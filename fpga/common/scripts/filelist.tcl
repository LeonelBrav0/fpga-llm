namespace eval filelist {
    proc sources {listfile root} {
        set files {}
        _read $listfile $root {} files
        return $files
    }

    proc _read {listfile root stack filesVar} {
        upvar 1 $filesVar files

        set listfile [file normalize $listfile]
        if {[lsearch -exact $stack $listfile] >= 0} {
            error "filelist: circular -f include of '$listfile'"
        }
        if {![file isfile $listfile]} {
            error "filelist: no such filelist '$listfile'"
        }
        lappend stack $listfile

        set fh [open $listfile r]
        set text [::read $fh]
        close $fh

        set lineno 0
        foreach line [split $text \n] {
            incr lineno
            set line [string trim $line]
            if {$line eq "" || [string match "#*" $line]} {
                continue
            }

            set where "$listfile:$lineno"
            set line [_expand $line $where]

            if {[lindex $line 0] eq "-f"} {
                if {[llength $line] != 2} {
                    error "filelist: $where: -f takes exactly one filelist path"
                }
                _read [_resolve [lindex $line 1] $root] $root $stack files
                continue
            }

            if {[string match "-*" $line]} {
                error "filelist: $where: unknown directive '$line'"
            }

            set path [_resolve $line $root]
            if {![file isfile $path]} {
                error "filelist: $where: no such file '$path'"
            }
            if {[lsearch -exact $files $path] < 0} {
                lappend files $path
            }
        }
    }

    proc _expand {line where} {
        while {[regexp {\$\{([A-Za-z_][A-Za-z0-9_]*)(:-([^\}]*))?\}} $line match name dflt_part dflt]} {
            if {[info exists ::env($name)]} {
                set value $::env($name)
            } elseif {$dflt_part ne ""} {
                set value $dflt
            } else {
                error "filelist: $where: environment variable '$name' is not set"
            }
            set i [string first $match $line]
            set line [string replace $line $i [expr {$i + [string length $match] - 1}] $value]
        }
        return $line
    }

    proc _resolve {path root} {
        if {[file pathtype $path] eq "absolute"} {
            return [file normalize $path]
        }
        return [file normalize [file join $root $path]]
    }
}
