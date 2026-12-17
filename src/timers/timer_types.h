#pragma once

#include <stdint.h>
enum TIMER_NUMBER
{
	TIMER2 = 0,
	TIMER3,
	TIMER4,
	TIMER5,

	TIMER1,

	TIMER9,
	TIMER10,
	TIMER11

};

enum TIMER_CHANNEL
{
	ch1 = 1,
	ch2 = 2,
	ch3 = 3,
	ch4 = 4,
};

struct TIMMER_CHANNEL_ARRAY
{
	enum TIMER_CHANNEL channels[4];
	uint8_t			   channel_count;
};

struct full_timer
{
	uint32_t short_timer;
	uint32_t long_timer;
};

static const enum TIMER_NUMBER clock_timer	   = TIMER2;
static const enum TIMER_NUMBER scheduler_timer = TIMER5;
static const enum TIMER_NUMBER misc_timer	   = TIMER3;
static const enum TIMER_NUMBER pwm_timer	   = TIMER4; // Unchangeable !
