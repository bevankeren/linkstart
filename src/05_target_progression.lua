-- ============================================================================
-- FLUFFY (LINK START) — 05 TARGET PROGRESSION (AIM TAB REMOVED IN QOL UPDATE)
-- ============================================================================
do
	ClientCtx.LockState = nil
	if ClientCtx.S and ClientCtx.S.aim then
		ClientCtx.S.aim.enabled = false
	end
end
