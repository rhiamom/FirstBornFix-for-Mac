-- FirstBornFix for Mac: a friendly front end for FirstBornFix.sh (bundled in Resources).
property appTitle : "FirstBornFix"
property intro : "Fixes First-Born Syndrome in The Sims 2 Super Collection (Mac App Store, version 1.2.5): babies born in later play sessions no longer copy the first baby's genes." & return & return & "Your saves, neighborhoods and Downloads are not touched. Quit The Sims 2 before installing or uninstalling."

on run
	set fixScript to POSIX path of (path to resource "FirstBornFix.sh")
	repeat
		set curStatus to my runFix(fixScript, "--status", false)
		set choice to button returned of (display dialog intro & return & return & "Status: " & curStatus buttons {"Quit", "Uninstall", "Install"} default button "Install" cancel button "Quit" with title appTitle with icon note)
		if choice is "Install" then
			my report(my runFix(fixScript, "", true))
		else if choice is "Uninstall" then
			my report(my runFix(fixScript, "--uninstall", true))
		end if
	end repeat
end run

on runFix(fixScript, opt, asAdmin)
	set cmd to "FBF_GUI=1 /bin/zsh " & quoted form of fixScript & " " & opt & " 2>&1"
	try
		if asAdmin then
			return do shell script cmd with administrator privileges
		else
			return do shell script cmd
		end if
	on error msg number n
		if n is -128 then return "Cancelled. Nothing was changed."
		if msg starts with "ERROR: " then set msg to text 8 thru -1 of msg
		return "Problem: " & msg
	end try
end runFix

on report(msg)
	display dialog msg buttons {"OK"} default button "OK" with title appTitle with icon note
end report
