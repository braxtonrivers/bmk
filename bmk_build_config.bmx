SuperStrict

' bmk_build_config.bmx -- Encapsulated build configuration
'
' This type wraps all the scattered global options into a single object.
' It provides a migration path away from mutable globals: new code should
' use buildConfig.xxx instead of opt_xxx. The SyncFromGlobals / SyncToGlobals
' methods bridge old and new code during the transition.
'
' Phase 2A of the BlitzMax NG refactor plan.

Import "bmk_config.bmx"

' BMK_ABI_VERSION is defined in version.bmx (imported via bmk_config.bmx).

Type TBuildConfig

	' --- Architecture & Platform ---
	Field arch:String
	Field archSet:Int
	Field targetPlatform:String
	Field targetPlatformSet:Int

	' --- Build Mode ---
	Field debug:Int
	Field release:Int
	Field threaded:Int
	Field configMung:String

	' --- Output ---
	Field outFile:String
	Field inFile:String
	Field appType:String = "console"
	Field appStub:String = "brl.appstub"
	Field framework:String

	' --- Feature Flags ---
	Field universal:Int
	Field gdbDebug:Int
	Field gdbDebugSet:Int
	Field standalone:Int
	Field standaloneSet:Int
	Field quickScan:Int
	Field quickScanSet:Int
	Field noStrictUpgrade:Int
	Field noStrictUpgradeSet:Int
	Field warnOver:Int
	Field warnOverSet:Int
	Field musl:Int
	Field muslSet:Int
	Field staticBuild:Int
	Field staticSet:Int
	Field boot:Int
	Field manifest:Int = True
	Field single:Int
	Field noDef:Int
	Field noHead:Int
	Field requireOverride:Int
	Field overrideError:Int
	Field noPie:Int
	Field noPieSet:Int
	Field upx:Int
	Field userDefs:String
	Field gprof:Int
	Field hi:Int
	Field coverage:Int
	Field noAutoSuperStrict:Int
	Field noProgress:Int

	' --- Diagnostic ---
	Field verbose:Int
	Field quiet:Int
	Field execute:Int
	Field kill:Int
	Field modFilter:String = "."
	Field all:Int
	Field noLog:Int
	Field dumpBuild:Int

	' --- ABI ---
	Field abiVersion:Int = BMK_ABI_VERSION

	' Populate this config from the current global variables.
	' Use this after ParseConfigArgs to capture the globals into a
	' structured object.
	Method SyncFromGlobals()
		arch = opt_arch
		archSet = opt_arch_set
		targetPlatform = opt_target_platform
		targetPlatformSet = opt_target_platform_set

		debug = opt_debug
		release = opt_release
		threaded = opt_threaded
		configMung = opt_configmung

		outFile = opt_outfile
		inFile = opt_infile
		appType = opt_apptype
		appStub = opt_appstub
		framework = opt_framework

		universal = opt_universal
		gdbDebug = opt_gdbdebug
		gdbDebugSet = opt_gdbdebug_set
		standalone = opt_standalone
		standaloneSet = opt_standalone_set
		quickScan = opt_quickscan
		quickScanSet = opt_quickscan_set
		noStrictUpgrade = opt_nostrictupgrade
		noStrictUpgradeSet = opt_nostrictupgrade_set
		warnOver = opt_warnover
		warnOverSet = opt_warnover_set
		musl = opt_musl
		muslSet = opt_musl_set
		staticBuild = opt_static
		staticSet = opt_static_set
		boot = opt_boot
		manifest = opt_manifest
		single = opt_single
		noDef = opt_nodef
		noHead = opt_nohead
		requireOverride = opt_require_override
		overrideError = opt_override_error
		noPie = opt_nopie
		noPieSet = opt_nopie_set
		upx = opt_upx
		userDefs = opt_userdefs
		gprof = opt_gprof
		hi = opt_hi
		coverage = opt_coverage
		noAutoSuperStrict = opt_no_auto_superstrict
		noProgress = opt_no_progress

		verbose = opt_verbose
		quiet = opt_quiet
		execute = opt_execute
		kill = opt_kill
		modFilter = opt_modfilter
		all = opt_all
		noLog = opt_nolog
		dumpBuild = opt_dumpbuild
	End Method

	' Push this config back to the global variables.
	' Use this when old code still reads globals directly.
	Method SyncToGlobals()
		opt_arch = arch
		opt_arch_set = archSet
		opt_target_platform = targetPlatform
		opt_target_platform_set = targetPlatformSet

		opt_debug = debug
		opt_release = release
		opt_threaded = threaded
		opt_configmung = configMung

		opt_outfile = outFile
		opt_infile = inFile
		opt_apptype = appType
		opt_appstub = appStub
		opt_framework = framework

		opt_universal = universal
		opt_gdbdebug = gdbDebug
		opt_gdbdebug_set = gdbDebugSet
		opt_standalone = standalone
		opt_standalone_set = standaloneSet
		opt_quickscan = quickScan
		opt_quickscan_set = quickScanSet
		opt_nostrictupgrade = noStrictUpgrade
		opt_nostrictupgrade_set = noStrictUpgradeSet
		opt_warnover = warnOver
		opt_warnover_set = warnOverSet
		opt_musl = musl
		opt_musl_set = muslSet
		opt_static = staticBuild
		opt_static_set = staticSet
		opt_boot = boot
		opt_manifest = manifest
		opt_single = single
		opt_nodef = noDef
		opt_nohead = noHead
		opt_require_override = requireOverride
		opt_override_error = overrideError
		opt_nopie = noPie
		opt_nopie_set = noPieSet
		opt_upx = upx
		opt_userdefs = userDefs
		opt_gprof = gprof
		opt_hi = hi
		opt_coverage = coverage
		opt_no_auto_superstrict = noAutoSuperStrict
		opt_no_progress = noProgress

		opt_verbose = verbose
		opt_quiet = quiet
		opt_execute = execute
		opt_kill = kill
		opt_modfilter = modFilter
		opt_all = all
		opt_nolog = noLog
		opt_dumpbuild = dumpBuild
	End Method

	' Return a string suitable for inclusion in cache keys / filenames.
	' This captures all flags that affect compilation output, including
	' the ABI version (bmx-ng/bmk#69).
	Method CacheKey:String()
		Local sb:TStringBuffer = New TStringBuffer
		sb.Append(configMung)
		sb.Append(".abi").Append(String(abiVersion))
		If arch Then
			sb.Append(".").Append(arch)
		End If
		If targetPlatform Then
			sb.Append(".").Append(targetPlatform)
		End If
		If gdbDebug Then
			sb.Append(".gdb")
		End If
		If musl Then
			sb.Append(".musl")
		End If
		If staticBuild Then
			sb.Append(".static")
		End If
		If coverage Then
			sb.Append(".cov")
		End If
		If gprof Then
			sb.Append(".gprof")
		End If
		If userDefs Then
			' Include user-defined conditionals in cache key (bmx-ng/bmk#93)
			sb.Append(".ud_").Append(userDefs)
		End If
		Return sb.ToString()
	End Method

	' Check if this config represents a debug build.
	Method IsDebug:Int()
		Return debug And Not release
	End Method

	' Check if this config represents a release build.
	Method IsRelease:Int()
		Return release
	End Method

	' Return a human-readable summary of the build configuration.
	Method ToString:String()
		Local sb:TStringBuffer = New TStringBuffer
		sb.Append("TBuildConfig {")
		sb.Append(" arch=").Append(arch)
		sb.Append(" platform=").Append(targetPlatform)
		If debug Then sb.Append(" debug")
		If release Then sb.Append(" release")
		If threaded Then sb.Append(" threaded")
		If standalone Then sb.Append(" standalone")
		If universal Then sb.Append(" universal")
		If gdbDebug Then sb.Append(" gdb")
		If musl Then sb.Append(" musl")
		If staticBuild Then sb.Append(" static")
		If coverage Then sb.Append(" coverage")
		If userDefs Then sb.Append(" ud=").Append(userDefs)
		sb.Append(" abi=").Append(String(abiVersion))
		sb.Append(" }")
		Return sb.ToString()
	End Method

End Type

' Global singleton -- the canonical build configuration.
' New code should prefer reading from this over the opt_xxx globals.
Global buildConfig:TBuildConfig = New TBuildConfig
