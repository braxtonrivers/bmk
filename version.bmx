SuperStrict

Const BMK_VERSION:String = "3.59"

' ABI version for cache invalidation (bmx-ng/bmk#69).
' Bump this integer whenever compiler output format, calling conventions,
' linker flags, or module interface layout changes in a way that makes
' previously compiled modules incompatible.
Const BMK_ABI_VERSION:Int = 1
