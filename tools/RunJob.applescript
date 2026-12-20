on run argv
    if (count argv) = 0 then
        set configFile to POSIX path of (choose file with prompt "Select a ParrisScan job")
    else
        set configFile to item 1 of argv
    end if
    if (count argv) > 1 then
        set appPath to item 2 of argv
    else
        set appPath to "/Applications/ParrisScan.app"
    end if
    return do shell script quoted form of (appPath & "/Contents/MacOS/Scan") & " --job " & quoted form of configFile
end run
