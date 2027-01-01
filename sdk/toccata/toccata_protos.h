/*
** This C prototypes file was generated automatically
** from a document file
** using doc2protos written by Claus Bönnhoff.
*/

ULONG T_IoErr(void);
BOOL T_RawPlayback(struct TagItem *);
BOOL T_RawPlaybackTags(ULONG, ...);
BOOL T_SaveSettings(ULONG);
BOOL T_LoadSettings(ULONG);
WORD T_Expand(UBYTE, ULONG);
BOOL T_StartLevel(struct TagItem *);
BOOL T_StartLevelTags(ULONG, ...);
BOOL T_Capture(struct TagItem *);
BOOL T_CaptureTags(ULONG, ...);
BOOL T_Playback(struct TagItem *);
BOOL T_PlaybackTags(ULONG, ...);
void T_Pause(ULONG);
void T_Stop(ULONG);
void T_StopLevel(void);
ULONG T_FindFrequency(ULONG);
ULONG T_NextFrequency(ULONG);
void T_SetPart(struct TagItem *);
void T_SetPartTags(ULONG, ...);
void T_GetPart(struct TagItem *);
void T_GetPartTags(ULONG, ...);
struct TocHandle * T_Open(UBYTE *, struct TagItem *);
struct TocHandle * T_OpenTags(UBYTE *, ULONG, ... );
void T_Close(struct TocHandle *);
BOOL T_Play(struct TocHandle *, struct TagItem *);
BOOL T_PlayTags(struct TocHandle *, ULONG, ...);
BOOL T_Record(struct TocHandle *, struct TagItem *);
BOOL T_RecordTags(struct TocHandle *, ULONG, ...);
void T_Convert(APTR, APTR, ULONG, ULONG, ULONG);
ULONG T_BytesPerSample(ULONG);
struct MultiSoundHandle * T_OpenFile(UBYTE *, ULONG);
void T_CloseFile(struct MultiSoundHandle *);
LONG T_ReadFile(struct MultiSoundHandle *, UBYTE *, ULONG);
