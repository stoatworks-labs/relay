#include "Timing.h"

#include <chrono>
#include <cmath>

namespace relay::timing
{
namespace
{
/// Frames that must agree before the host's clock unit is settled.
constexpr int kVotes = 4;

/// Draws of one host instant that count as one: Resolume draws an instant
/// for its preview, its output and its thumbnails, repeating SetTime's
/// value. More than this many in a row is a stopped host clock, and then
/// every call counts again. The fleet's numbers.
constexpr int kMaxRepeats = 8;

double wallSeconds()
{
	using namespace std::chrono;
	static const steady_clock::time_point start = steady_clock::now();
	return duration_cast< duration< double > >( steady_clock::now() - start ).count();
}
} // namespace

void Clock::Observe( double hostTime )
{
	raw_ = hostTime;
}

double Clock::Tick()
{
	//A repeat: the host's reading is the one the last Tick saw. On the host's
	//clock that reading gives the same `elapsed` anyway; until the unit is
	//settled the clock runs on the wall, which does move between two draws of
	//one instant, so the preview and the output of a switching frame would
	//cut at different lines. A repeat neither votes nor moves anything.
	if( ticked_ && raw_ >= 0.0 && raw_ == tickRaw_ )
	{
		if( ++repeatRun_ <= kMaxRepeats )
			return elapsed;
	}
	else
		repeatRun_ = 0;
	ticked_  = true;
	tickRaw_ = raw_;

	const double wallNow = wallSeconds();
	if( wallStart_ < 0.0 )
		wallStart_ = wallNow;

	const double previousRaw = lastRaw_;
	if( scale_ == 0.0 && raw_ >= 0.0 && lastRaw_ >= 0.0 && lastWall_ >= 0.0 )
	{
		const double hostDelta = raw_ - lastRaw_;
		const double wallDelta = wallNow - lastWall_;

		//A paused host, a looping clip or a stalled frame tells us nothing.
		if( hostDelta > 0.0 && wallDelta >= 0.0005 )
		{
			const double ratio = hostDelta / wallDelta;
			if( ratio > 0.1 && ratio < 10.0 )
				++secondsVotes_;
			else if( ratio > 100.0 && ratio < 10000.0 )
				++millisVotes_;

			if( secondsVotes_ >= kVotes || millisVotes_ >= kVotes )
				scale_ = millisVotes_ > secondsVotes_ ? 0.001 : 1.0;
		}
	}

	if( raw_ >= 0.0 )
		lastRaw_ = raw_;
	lastWall_ = wallNow;

	//Until the unit is settled -- and for a host that never calls SetTime --
	//run on the real clock: wrong in origin but right in rate.
	const bool onHost    = raw_ >= 0.0 && scale_ != 0.0;
	const double seconds = onHost ? raw_ * scale_ : wallNow - wallStart_;

	//The epoch. Everything downstream is a difference, so the absolute value
	//of the host's clock never reaches the arithmetic -- see Timing.h.
	if( !epochSet_ )
	{
		epoch_     = seconds;
		epochSet_  = true;
		epochHost_ = onHost;
	}
	else if( onHost != epochHost_ )
	{
		//The clock just changed source -- in Resolume, the frame the unit vote
		//settles, four or five frames in. The epoch was taken on the wall
		//clock, from zero, so without this `elapsed` would jump to the host's
		//absolute time (88,000 s on a Mac Arena a minute after launch): a
		//pending operate fired at once, a bounce in progress was dropped and
		//a roll ended mid-swing. Carry on from where the old source left off,
		//by this frame's own step on the NEW clock: a step taken across the
		//two clocks would be meaningless.
		const double step = ( onHost && previousRaw >= 0.0 && raw_ > previousRaw ) ? ( raw_ - previousRaw ) * scale_ : 0.0;
		epoch_     = seconds - ( elapsed + step );
		epochHost_ = onHost;
	}

	elapsed = seconds - epoch_;
	return elapsed;
}



} // namespace relay::timing
