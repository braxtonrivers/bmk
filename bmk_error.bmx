SuperStrict

' bmk_error.bmx -- Structured build error types
'
' Replaces bare string Throw with typed exceptions that carry
' context about what failed, where, and (optionally) the command
' that was run. This helps users diagnose build failures faster.

Import BRL.StandardIO

Type TBuildError

	Field message:String
	Field sourcePath:String
	Field phase:String
	Field command:String
	
	Method Create:TBuildError(message:String, sourcePath:String = "", phase:String = "", command:String = "")
		Self.message = message
		Self.sourcePath = sourcePath
		Self.phase = phase
		Self.command = command
		Return Self
	End Method
	
	Method ToString:String()
		Local sb:String = "Build Error"
		
		If phase Then
			sb :+ " [" + phase + "]"
		End If
		
		sb :+ ": " + message
		
		If sourcePath Then
			sb :+ "~n  Source: " + sourcePath
		End If
		
		If command Then
			sb :+ "~n  Command: " + command
		End If
		
		Return sb
	End Method

End Type

Type TCompileError Extends TBuildError

	Method Create:TCompileError(message:String, sourcePath:String = "", phase:String = "compile", command:String = "")
		Super.Create(message, sourcePath, phase, command)
		Return Self
	End Method
	
End Type

Type TLinkError Extends TBuildError

	Field unresolvedSymbols:String[]

	Method Create:TLinkError(message:String, sourcePath:String = "", phase:String = "link", command:String = "")
		Super.Create(message, sourcePath, phase, command)
		Return Self
	End Method
	
End Type

Type TConfigError Extends TBuildError
	
	Method Create:TConfigError(message:String, sourcePath:String = "", phase:String = "config", command:String = "")
		Super.Create(message, sourcePath, phase, command)
		Return Self
	End Method

End Type

' Helper to throw a build error with consistent formatting.
Function ThrowBuildError(message:String, sourcePath:String = "", phase:String = "", command:String = "")
	Throw New TBuildError.Create(message, sourcePath, phase, command).ToString()
End Function

' Helper to throw a compile error.
Function ThrowCompileError(message:String, sourcePath:String = "", command:String = "")
	Throw New TCompileError.Create(message, sourcePath, "compile", command).ToString()
End Function

' Helper to throw a link error.
Function ThrowLinkError(message:String, sourcePath:String = "", command:String = "")
	Throw New TLinkError.Create(message, sourcePath, "link", command).ToString()
End Function
