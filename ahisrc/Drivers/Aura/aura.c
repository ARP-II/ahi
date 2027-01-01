/*
** Because of the massive number of interrupts the Aura "soundcard" needs,
** this driver does some *very* ugly things:
**  1) It requires both CIA-B timers.
**  2) It takes complete control over the level 6 interrupt. Make sure
**     nobody else is using it!
**
**  We use Timer A of CIA-B.
**
*/


#include <exec/exec.h>
#include <dos/dos.h>
#include <exec/interrupts.h>
#include <hardware/cia.h>
#include <resources/cia.h>

/* Use GG linker stubs: its inline macros lack LP3NB and LP3NRNB. */
#include <clib/cia_protos.h>
#include <proto/exec.h>
#include <proto/utility.h>
#include <proto/ahi_sub.h>

#include <devices/ahi.h>
#include <libraries/ahi_sub.h>

#include "library.h"

#define EQ ==
#define dd ((struct aura *) AudioCtrl->ahiac_DriverData)

#define RECBUFFERSIZE  2048   // in samples

#define STARTA_OR  CIACRAF_START
#define STOPA_AND  CIACRAF_TODIN | CIACRAF_PBON | CIACRAF_OUTMODE | CIACRAF_SPMODE
#define STOPB_AND  CIACRBF_ALARM | CIACRBF_PBON | CIACRBF_OUTMODE

typedef void (*InterruptCode)(void);

extern void InstallUglyInterruptHack(InterruptCode code __asm("a1"), struct aura *data __asm("a2"));
extern void UninstallUglyInterruptHack(struct aura *data __asm("a2"));
extern void DummyFunc(void);
extern void DummyInt(void);
extern void PlayIntMono(void);
extern void RecordIntMono(void);
extern void PlayAndRecordIntMono(void);
extern void PlayIntStereo(void);
extern void RecordIntStereo(void);
extern void PlayAndRecordIntStereo(void);
extern void SoftFunc(void);

static const InterruptCode IntCodeTable[] =
{
  DummyInt,
  PlayIntMono,
  RecordIntMono,
  PlayAndRecordIntMono,

  DummyInt,
  PlayIntStereo,
  RecordIntStereo,
  PlayAndRecordIntStereo

};

#define FREQUENCIES 23
const static ULONG frequency[FREQUENCIES] =
{
  4410,         // CD/10
  4800,         // DAT/10
  5513,         // CD/8
  6000,         // DAT/8
  7350,         // CD/6
  8000,         // µ- and A-Law, DAT/6
  9600,         // DAT/5
	11025,        // CD/4
  12000,        // DAT/4
	14700,        // CD/3
  16000,        // DAT/3
	17640,        // CD/2.5
  18900,
	19200,        // DAT/2.5
  22050,        // CD/2
	24000,        // DAT/2
  27429,
	29400,        // CD/1.5
  32000,        // DAT/1.5
	33075,
  37800,
	44100,        // CD
  48000         // DAT
};

struct CIA            *ciab = (struct CIA *)0xbfd000;
struct CIABase        *ciabbase = NULL;

BOOL InUse = FALSE;

BOOL DriverInit(struct DriverBase *AHIsubBase)
{
  ciabbase = OpenResource(CIABNAME);
  return ciabbase != NULL;
}

void DriverCleanup(struct DriverBase *AHIsubBase)
{
}

ULONG _AHIsub_AllocAudio(
    struct TagItem *tagList,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{

  // Only one user at the time!

  Forbid();
  if(InUse)
  {
    Permit();
    return AHISF_ERROR;
  }
  InUse = TRUE;
  Permit();


  if((AudioCtrl->ahiac_DriverData=AllocVec(sizeof(struct aura),MEMF_PUBLIC|MEMF_CLEAR)) != NULL)
  {

    /* Use the driver's UtilityBase, not libnix's startup-owned division helper. */
    dd->a_CIAperiod = UDivMod32(SysBase->ex_EClockFrequency * 2, AudioCtrl->ahiac_MixFreq);
    AudioCtrl->ahiac_MixFreq = UDivMod32(SysBase->ex_EClockFrequency, dd->a_CIAperiod) / 2;

    if((dd->a_AuraInt=AllocVec(sizeof(struct Interrupt),MEMF_PUBLIC|MEMF_ANY|MEMF_CLEAR)) != NULL)
    {
      dd->a_AuraInt->is_Node.ln_Type=NT_INTERRUPT;
      dd->a_AuraInt->is_Node.ln_Name=(STRPTR) LibName;
      dd->a_AuraInt->is_Data=AudioCtrl;
      // It will never be called anyway...
      dd->a_AuraInt->is_Code=(void (* )()) DummyFunc;

      // Allocate Timer A
      if( ! (AddICRVector((struct Library *) ciabbase,CIAICRB_TA,dd->a_AuraInt)))
      {
        dd->a_GotTimerA = TRUE;

        // Allocate Timer B
        if ( ! (AddICRVector((struct Library *)ciabbase,CIAICRB_TB,dd->a_AuraInt)))
        {
          dd->a_GotTimerB = TRUE;

          // Stop both timers, set 02 pulse count-down mode, set continuous mode
          Disable();
          ciab->ciacra &= STOPA_AND;
          ciab->ciacrb &= STOPB_AND;
          Enable();

          InstallUglyInterruptHack(DummyInt, (struct aura *)AudioCtrl->ahiac_DriverData);

          if((dd->a_SoftInt = AllocVec(
              sizeof(struct Interrupt),MEMF_PUBLIC|MEMF_ANY|MEMF_CLEAR)) != NULL)
          {
            dd->a_SoftInt->is_Node.ln_Type=NT_INTERRUPT;
            dd->a_SoftInt->is_Node.ln_Name=(STRPTR) LibName;
            dd->a_SoftInt->is_Data=AudioCtrl;
            dd->a_SoftInt->is_Code=(void (* )()) SoftFunc;

            if(TRUE)         // FIXIT: Check if hardware is present...
            {
              return AHISF_KNOWSTEREO|AHISF_CANRECORD|AHISF_MIXING|AHISF_TIMING;
            }
          }
        }
      }
    }
  }
  return AHISF_ERROR;
}

void _AHIsub_FreeAudio(
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{
  if(AudioCtrl->ahiac_DriverData)
  {
    if(dd->a_GotTimerA && dd->a_GotTimerB)
    {
      UninstallUglyInterruptHack((struct aura *)AudioCtrl->ahiac_DriverData);
    }

    if(dd->a_GotTimerA)
    {
      RemICRVector((struct Library *)ciabbase,CIAICRB_TA,dd->a_AuraInt);
    }
    if(dd->a_GotTimerB)
    {
      RemICRVector((struct Library *)ciabbase,CIAICRB_TB,dd->a_AuraInt);
    }
    FreeVec(dd->a_SoftInt);
    FreeVec(dd->a_AuraInt);
    FreeVec(AudioCtrl->ahiac_DriverData);
    AudioCtrl->ahiac_DriverData=NULL;
  }

  InUse = FALSE;
}



ULONG _AHIsub_Start(
    ULONG Flags,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{

  if(Flags & AHISF_PLAY)
  {
    AHIsub_Stop(AHISF_PLAY,AudioCtrl);

    if(!(dd->a_MixBuffer1=AllocVec(AudioCtrl->ahiac_BuffSize,MEMF_PUBLIC|MEMF_CLEAR|MEMF_ANY)))
      return AHIE_NOMEM;

    if(!(dd->a_MixBuffer2=AllocVec(AudioCtrl->ahiac_BuffSize,MEMF_PUBLIC|MEMF_CLEAR|MEMF_ANY)))
      return AHIE_NOMEM;

    dd->a_Status |= STATUS_PLAY;

    switch(AudioCtrl->ahiac_BuffType)
    {
      case AHIST_M16S:
        dd->a_Status &= ~STATUS_STEREO;
        break;
      case AHIST_S16S:
        dd->a_Status |= STATUS_STEREO;
        break;
      default:
        return AHIE_BADSAMPLETYPE;
    }
    InstallUglyInterruptHack(IntCodeTable[dd->a_Status],
        (struct aura *)AudioCtrl->ahiac_DriverData);

/*
    KPrintF("DummyInt: 0x%08lx\n",DummyInt);
    KPrintF("PlayIntMono: 0x%08lx\n",PlayIntMono);
    KPrintF("RecordIntMono: 0x%08lx\n",RecordIntMono);
    KPrintF("PlayAndRecordIntMono: 0x%08lx\n",PlayAndRecordIntMono);

    KPrintF("DummyInt: 0x%08lx\n",DummyInt);
    KPrintF("PlayIntStereo: 0x%08lx\n",PlayIntStereo);
    KPrintF("RecordIntStereo: 0x%08lx\n",RecordIntStereo);
    KPrintF("PlayAndRecordIntStereo: 0x%08lx\n",PlayAndRecordIntStereo);

    KPrintF("Code: 0x%08lx\n",IntCodeTable[dd->a_Status]);
*/
// Start the interval timer - we will start the counter after
// writing the low, and high byte counter values

    ciab->ciatalo = dd->a_CIAperiod & 0xff;
    ciab->ciatahi = dd->a_CIAperiod>>8;

// Turn on start bit

    Disable();
    ciab->ciacra |= STARTA_OR;
    Enable();
  }

  if(Flags & AHISF_RECORD)
  {
    if(!(dd->a_RecBuffer1=AllocVec(RECBUFFERSIZE<<2,MEMF_ANY)))
      return AHIE_NOMEM;
    if(!(dd->a_RecBuffer2=AllocVec(RECBUFFERSIZE<<2,MEMF_ANY)))
      return AHIE_NOMEM;
    if(!(dd->a_RecMessage=AllocVec(sizeof(struct AHIRecordMessage),MEMF_ANY|MEMF_CLEAR)))
      return AHIE_NOMEM;

    dd->a_RecMessage->ahirm_Type=AHIST_S16S;

    dd->a_Status |= STATUS_RECORD;
    InstallUglyInterruptHack(IntCodeTable[dd->a_Status],
        (struct aura *)AudioCtrl->ahiac_DriverData);

// Start the interval timer - we will start the counter after
// writing the low, and high byte counter values

    ciab->ciatalo = dd->a_CIAperiod & 0xff;
    ciab->ciatahi = dd->a_CIAperiod>>8;

// Turn on start bit

    Disable();
    ciab->ciacra |= STARTA_OR;
    Enable();
  }

  return AHIE_OK;
}

ULONG _AHIsub_Update(
    ULONG Flags,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{
  return AHIE_OK;
}


ULONG _AHIsub_Stop(
    ULONG Flags,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{
  if(Flags & AHISF_PLAY)
  {
    dd->a_Status &= ~STATUS_PLAY;
    InstallUglyInterruptHack(IntCodeTable[dd->a_Status],
        (struct aura *)AudioCtrl->ahiac_DriverData);

    FreeVec(dd->a_MixBuffer1);
    dd->a_MixBuffer1=NULL;
    FreeVec(dd->a_MixBuffer2);
    dd->a_MixBuffer2=NULL;
  }

  if(Flags & AHISF_RECORD)
  {
    dd->a_Status &= ~STATUS_RECORD;
    InstallUglyInterruptHack(IntCodeTable[dd->a_Status],
        (struct aura *)AudioCtrl->ahiac_DriverData);

    FreeVec(dd->a_RecBuffer1);
    dd->a_RecBuffer1=NULL;
    FreeVec(dd->a_RecBuffer2);
    dd->a_RecBuffer2=NULL;
    FreeVec(dd->a_RecMessage);
    dd->a_RecMessage=NULL;
  }

  if(!(dd->a_Status & (STATUS_PLAY | STATUS_RECORD)))
  {
    // Stop timer, set 02 pulse count-down mode, set continuous mode
    Disable();
    ciab->ciacra &= STOPA_AND;
    Enable();
  }
  return AHIE_OK;
}



LONG _AHIsub_GetAttr(
    ULONG Attribute,
    LONG Argument,
    LONG Default,
    struct TagItem *tagList,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{
  switch(Attribute)
  {
    case AHIDB_Bits:
      return 12;
    case AHIDB_Frequencies:
      return FREQUENCIES;
    case AHIDB_Frequency: // Index->Frequency
      return (LONG) frequency[Argument];
    case AHIDB_Index: // Frequency->Index
    {
      int i;
      
      if(Argument<=frequency[0])
        return 0;
      if(Argument>=frequency[FREQUENCIES-1])
        return FREQUENCIES-1;
      for(i=1;i<FREQUENCIES;i++)
        if(frequency[i]>Argument)
        {
          if( (Argument-frequency[i-1]) < (frequency[i]-Argument) )
            return i-1;
          else
            return i;
        }
      return 0;  // Will not happen
    }
    case AHIDB_Author:
      return (LONG) "Martin 'Leviticus' Blom";
    case AHIDB_Copyright:
      return (LONG) "Public Domain";
    case AHIDB_Version:
      return (LONG) LibIDString;
    case AHIDB_Annotation:
      return (LONG) "This driver plays some very nasty tricks with the\n"
                    "Level 6 interrupt, and will not work unless it can\n"
                    "get full control over both timer A and B.";
      break;
    case AHIDB_Record:
      return TRUE;
    case AHIDB_FullDuplex:
      return TRUE;
    case AHIDB_Realtime:
      return TRUE;
    case AHIDB_MaxRecordSamples:
      return RECBUFFERSIZE;
    case AHIDB_MinMonitorVolume:
    case AHIDB_MaxMonitorVolume:
      return 0x00000;
    case AHIDB_MinInputGain:
    case AHIDB_MaxInputGain:
    case AHIDB_MinOutputVolume:
    case AHIDB_MaxOutputVolume:
      return 0x10000;
    case AHIDB_Inputs:
    case AHIDB_Outputs:
      return 1;
    case AHIDB_Input:
    case AHIDB_Output:
      return (LONG) "Line";
    default:
      return Default;
  }
}

LONG _AHIsub_HardwareControl(
    ULONG attribute,
    LONG argument,
    struct AHIAudioCtrlDrv *AudioCtrl,
    struct DriverBase *AHIsubBase )
{
  switch (attribute)
  {
    case AHIC_MonitorVolume_Query:
      return 0;
    case AHIC_InputGain_Query:
    case AHIC_OutputVolume_Query:
      return 0x10000;
    case AHIC_Input_Query:
      return 0;                       // There is only one input
    case AHIC_Output_Query:
      return 0;                       // There is only one output
  }
  return FALSE;
}
