/*
     AHI - Hardware independent audio subsystem
     Copyright (C) 1996-2005 Martin Blom <martin@blom.org>
     
     This library is free software; you can redistribute it and/or
     modify it under the terms of the GNU Library General Public
     License as published by the Free Software Foundation; either
     version 2 of the License, or (at your option) any later version.
     
     This library is distributed in the hope that it will be useful,
     but WITHOUT ANY WARRANTY; without even the implied warranty of
     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
     Library General Public License for more details.
     
     You should have received a copy of the GNU Library General Public
     License along with this library; if not, write to the
     Free Software Foundation, Inc., 59 Temple Place - Suite 330, Cambridge,
     MA 02139, USA.
*/

/******************************************************************************
** Add-Routines ***************************************************************
******************************************************************************/

/* m68k:

LONG	  Samples		 4(sp) long		Samples
LONG	  ScaleLeft		 8(sp) long		ScaleLeft
LONG	  ScaleRight		12(sp) long		ScaleRight
LONG	 *StartPointLeft	16(sp) long		StartPointLeft
LONG	 *StartPointRight	20(sp) long		StartPointRight
void	 *Src			24(sp) long		Src
void	**Dst			28(sp) long		Dst
LONG	  FirstOffsetI		32(sp) long		FirstOffsetI
Fixed64	  Add			36(sp) long long	Add
Fixed64	 *Offset		44(sp) long		Offset
BOOL	  StopAtZero		50(sp) word		StopAtZero

*/

.set	Samples,	11*4 + 4
.set	ScaleLeft,	11*4 + 8
.set	ScaleRight,	11*4 + 12
.set	StartPointLeft,	11*4 + 16
.set	StartPointRight,11*4 + 20
.set	Src,		11*4 + 24
.set	Dst,		11*4 + 28
.set	FirstOffsetI,	11*4 + 32
.set	AddI,		11*4 + 36
.set	AddF,		11*4 + 40
.set	Offset,		11*4 + 44
.set	StopAtZero,	11*4 + 50

/*

Register usage:

d0	counter
d1	scaleleft
d2	scaleright
d3	int offset
d4.w	fract offset
d5	int add
d6.w	fract offset
a0	src
a1	dst
a2	firstoffset
a5	left lastpoint
a6	right lastpoint

*/

	.text

	.globl	_AddByteMono
	.globl	_AddLofiByteMono
	.globl	_AddByteStereo
	.globl	_AddLofiByteStereo
	.globl	_AddBytesMono
	.globl	_AddLofiBytesMono
	.globl	_AddBytesStereo
	.globl	_AddLofiBytesStereo
	.globl	_AddWordMono
	.globl	_AddLofiWordMono
	.globl	_AddWordStereo
	.globl	_AddLofiWordStereo
	.globl	_AddWordsMono
	.globl	_AddLofiWordsMono
	.globl	_AddWordsStereo
	.globl	_AddLofiWordsStereo
	.globl	_AddByteMonoB
	.globl	_AddLofiByteMonoB
	.globl	_AddByteStereoB
	.globl	_AddLofiByteStereoB
	.globl	_AddBytesMonoB
	.globl	_AddLofiBytesMonoB
	.globl	_AddBytesStereoB
	.globl	_AddLofiBytesStereoB
	.globl	_AddWordMonoB
	.globl	_AddLofiWordMonoB
	.globl	_AddWordStereoB
	.globl	_AddLofiWordStereoB
	.globl	_AddWordsMonoB
	.globl	_AddLofiWordsMonoB
	.globl	_AddWordsStereoB
	.globl	_AddLofiWordsStereoB

/* Skip silent frames: move the offset (d3, d4.w) and the destination pointer
   (a1) past d0 frames and write nothing. Uses d5/d6 (the add); returns d0 = 0
   and scratches d1 and d2.

   shift  log2 of the bytes per frame in the mixing buffer: 1 and 2 for 16 bit
          mono and stereo, 2 and 3 for the 32 bit HiFi buffers
   fop    what to do with the fraction: add or sub
   iop    what to do with the integer part: add or sub
   hifi   1 for the HiFi routines: the offset moves past all frames but the
          last. The caller goes on at its exit (8f), which fetches the
          endpoint of that last frame as the next start point and then takes
          the last step. The destination pointer moves past all of them. */

	.macro	silence	name, shift, fop, iop, hifi
\name:
 .if	\hifi
	subq.l	#1,d0
 .endif
 .if	CPU < 68060
	move.w	d5,d1			/* AddI<65535 */
	swap.w	d1
	move.w	d6,d1			/* d1=Add<<16  */
	mulu.l	d0,d2:d1
	\fop\().w	d1,d4			/* New OffsetF (X) */
	move.w	d2,d1
	swap.w	d1			/* d1=d2:d1>>16 */
	\iop\()x.l	d1,d3			/* New OffsetI */
 .else
	move.l	d5,d1
	mulu.l	d0,d1			/* OffsI*Samples */
	move.l	d6,d2
	\iop\().l	d1,d3			/* New OffsetI (1) */
	mulu.l	d0,d2			/* OffsF*Samples... */
	\fop\().w	d2,d4			/* New OffsetF (X) */
	clr.w	d2
	swap.w	d2			/* ...>>16 */
	\iop\()x.l	d2,d3			/* New OffsetI (2) */
 .endif
	lsl.l	#\shift,d0
	add.l	d0,a1			/* Update dst pointer */
 .if	\hifi
	addq.l	#1<<\shift,a1		/* ...for the last frame too */
 .endif
	moveq	#0,d0
	rts
	.endm

	silence	AddSilenceMono,        2, add, add, 1
	silence	AddSilenceStereo,      3, add, add, 1
	silence	AddSilenceMonoB,       2, sub, sub, 1
	silence	AddSilenceStereoB,     3, sub, sub, 1
	silence	AddLofiSilenceMono,    1, add, add, 0
	silence	AddLofiSilenceStereo,  2, add, add, 0
	silence	AddLofiSilenceMonoB,   1, sub, sub, 0
	silence	AddLofiSilenceStereoB, 2, sub, sub, 0

/* Playing backwards: the add is subtracted from the offset (d3, d4.w).

   The HiFi routines take the sample after the one at d3 as the start point
   (a3/a4), which is there except at the first frame of a sound, and the one
   at d3 as the end point (d7). They swap the two before interpolating, so
   that the fraction in d4.w can be used as it is:

	end + (start - end) * fraction

   With a fraction of 0 that is the sample at d3, and nothing before it is
   read. The fraction is used with 15 bits, as in the C routines: lsr.w
   halves it, and addx.w puts back the bit that fell out (muls leaves X
   alone). */

	.macro	prelude

	movem.l	d2-d7/a2-a6,-(sp)
	move.l	(Samples,sp),d0			/* counter */
	move.l	(ScaleLeft,sp),d1
 	move.l	(ScaleRight,sp),d2
	move.l	(Src,sp),a0
	move.l	([Dst,sp]),a1
	move.l	(FirstOffsetI,sp),a2
	move.l	(AddI,sp),d5			/* Integer add */
	moveq	#0,d6
	move.w	(AddF,sp),d6			/* Fraction add (upper 16 bits) */
	move.l	([Offset,sp],0),d3		/* Integer offset */
	moveq	#0,d4
	move.w	([Offset,sp],4),d4		/* Fraction offset (upper 16 bits) */
	suba.l	a5,a5
	suba.l	a6,a6

	.endm

	.macro	postlude

	sub.l	(Samples,sp),d0
	neg.l	d0				/* Return Samples - d0 */
	movem.l	(sp)+,d2-d7/a2-a6

	.endm

###############################################################################

_AddByteMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddSilenceMono
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(-1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.b	(-1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l),d7			/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts


_AddLofiByteMono:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddLofiSilenceMono
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l),d7
	extb.l	d7

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	d7
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	d7
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	d7,a5				/* update lastsample */

	muls.w	d1,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l),d7
	ext.w	d7

	muls.w	d1,d7
 	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts
	
###############################################################################

_AddBytesMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceMono
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(-2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(-1,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.b	(-2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(-1,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.b	(1,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiBytesMono:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceMono
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddByteStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddSilenceStereo
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(-1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.b	(-1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l),d7			/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiByteStereo:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereo
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
4:	/* .got_sample */
	move.b	(0,a0,d3.l),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts
	
###############################################################################

_AddBytesStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceStereo
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(-2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(-1,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.b	(-2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(-1,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.b	(1,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiBytesStereo:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereo
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts
	
###############################################################################

_AddWordMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddSilenceMono
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(-2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.w	(-2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddLofiSilenceMono
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	d7
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	d7
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	d7,a5				/* update lastsample */

	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7

	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordsMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceMono
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(-4,a0,d3.l*4),a3		/* sign extend */
	move.w	(-2,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.w	(-4,a0,d3.l*4),a3		/* sign extend */
	move.w	(-2,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.w	(2,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordsMono:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceMono
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddSilenceStereo
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(-2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.w	(-2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereo
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordsStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceStereo
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(-4,a0,d3.l*4),a3		/* sign extend */
	move.w	(-2,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.w	(-4,a0,d3.l*4),a3		/* sign extend */
	move.w	(-2,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a3,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	sub.l	a4,d7
	asr.l	#1,d7
	muls.l	d4,d7
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.w	(2,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordsStereo:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereo
	bra	7f

0:	/* .next_sampleZ */
	add.w	d6,d4
	addx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	add.w	d6,d4
	addx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	add.w	d6,d4
	addx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts
	
###############################################################################

_AddByteMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddSilenceMonoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.b	(1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l),d7			/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiByteMonoB:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddLofiSilenceMonoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l),d7
	extb.l	d7

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	d7
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	d7
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	d7,a5				/* update lastsample */

	muls.w	d1,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l),d7
	ext.w	d7

	muls.w	d1,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddBytesMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceMonoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(3,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.b	(2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(3,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.b	(1,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiBytesMonoB:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceMonoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddByteStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddSilenceStereoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.b	(1,a0,d3.l),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l),d7			/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiByteStereoB:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddBytesStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceStereoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.b	(2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(3,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.b	(2,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a3				/* sign extend */
	move.b	(3,a0,d3.l*2),d7
	lsl.w	#8,d7
	move.w	d7,a4				/* sign extend */
4:	/* .got_sample */
	move.b	(0,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.b	(1,a0,d3.l*2),d7
	lsl.w	#8,d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.b	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.b	(1,a0,d3.l*2),d7		/* Fetch last endpoint */
	lsl.w	#8,d7
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiBytesStereoB:
	prelude
	asr.l	#8,d1
	asr.l	#8,d2

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.b	(0,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a3				/* sign extend */

	move.b	(1,a0,d3.l*2),d7
	ext.w	d7
	move.w	d7,a4				/* sign extend */

	move.l	a3,d7
	muls.w	d1,d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.w	d2,d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddSilenceMonoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.w	(2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	bsr	AddLofiSilenceMonoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordsMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceMonoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(4,a0,d3.l*4),a3		/* sign extend */
	move.w	(6,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.w	(4,a0,d3.l*4),a3		/* sign extend */
	move.w	(6,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.w	(2,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordsMonoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceMonoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddSilenceStereoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	bra.b	4f
3:	/* .not_first */
	move.w	(2,a0,d3.l*2),a3		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*2),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*2),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*2),a3		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a3,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

###############################################################################

_AddWordsStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne	2f
	tst.l	d2
	bne	2f
	bsr	AddSilenceStereoB
	bra	8f			/* the last frame is left to .exit */

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_firstZ */
	move.w	(4,a0,d3.l*4),a3		/* sign extend */
	move.w	(6,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sampleZ */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+

	subq.l	#1,d0
	bne	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	cmp.l	a2,d3
	bne.b	3f
	move.l	([StartPointLeft,sp]),a3
	move.l	([StartPointRight,sp]),a4
	bra.b	4f
3:	/* .not_first */
	move.w	(4,a0,d3.l*4),a3		/* sign extend */
	move.w	(6,a0,d3.l*4),a4		/* sign extend */
4:	/* .got_sample */
	move.w	(0,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a3
	sub.l	a3,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a3

	move.w	(2,a0,d3.l*4),d7
	ext.l	d7
	exg	d7,a4
	sub.l	a4,d7
	lsr.w	#1,d4
	muls.l	d4,d7
	addx.w	d4,d4
	asr.l	#7,d7
	asr.l	#8,d7
	add.l	d7,a4

	move.l	a3,d7
	muls.l	d1,d7
	add.l	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	add.l	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	move.w	(0,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointLeft,sp])

	move.w	(2,a0,d3.l*4),d7		/* Fetch last endpoint */
	ext.l	d7
	move.l	d7,([StartPointRight,sp])

	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

_AddLofiWordsStereoB:
	prelude

	tst.w	(StopAtZero,sp)
	bne.b	1f
	tst.l	d1
	bne.b	2f
	tst.l	d2
	bne.b	2f
	bsr	AddLofiSilenceStereoB
	bra	7f

0:	/* .next_sampleZ */
	sub.w	d6,d4
	subx.l	d5,d3
1:	/* .first_sampleZ */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	tst.l	a5
	bgt.b	5f
	beq.b	6f
	tst.l	a3
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a3
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a3,a5				/* update lastsample */

	tst.l	a6
	bgt.b	5f
	beq.b	6f
	tst.l	a4
	bge.b	7f
	bra.b	6f
5:	/* .lastpoint_gtZ */
	tst.l	a4
	ble.b	7f
6:	/* .lastpoint_checkedZ */
	move.l	a4,a6				/* update lastsample */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+

	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

0:	/* .next_sample */
	sub.w	d6,d4
	subx.l	d5,d3
2:	/* .first_sample */
	move.w	(0,a0,d3.l*4),a3		/* sign extend */

	move.w	(2,a0,d3.l*4),a4		/* sign extend */

	move.l	a3,d7
	muls.l	d1,d7
	swap.w	d7
	add.w	d7,(a1)+
	move.l	a4,d7
	muls.l	d2,d7
	swap.w	d7
	add.w	d7,(a1)+
	
	subq.l	#1,d0
	bne.b	0b
	bra.b	8f

7:	/* .abort */
	moveq	#0,d5				/* Prevent the last add */
	moveq	#0,d6
8:	/* .exit */
	sub.w	d6,d4
	subx.l	d5,d3

	move.l	d3,([Offset,sp],0)		/* Integer offset */
	move.w	d4,([Offset,sp],4)		/* Fraction offset (16 bit) */

	move.l	a1,([Dst,sp])

	postlude
	rts

	.end
