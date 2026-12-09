-- cmd+w in Helium (karabiner/helium_cmdw_rule.json): close the tab, but never the window's last one.
-- Last tab: a real page becomes the new tab page; the new tab page itself stays.
on run
	set newTabURL to "file:///Users/whyyor/Configration/helium/newtab.html"
	tell application "Helium"
		if (count of windows) is 0 then return
		set w to front window
		set n to count of tabs of w
		set u to URL of active tab of w
		if n > 1 then
			close active tab of w
			return
		end if
		if u does not contain "newtab" then
			set old to active tab of w
			make new tab at end of tabs of w with properties {URL:newTabURL}
			close old
			return
		end if
	end tell
	display notification "Last tab · quit with cmd+q" with title "Helium"
end run
