#pragma once

#include <FFGLSDK.h>

namespace relay
{
/**
    The host's GL state, taken on the way into a GL call and put back on every
    way out: the fleet's `HostGLState` (wipe's, which binds the same two units),
    cut to what this plugin touches.

    Every `ffglex::Scoped*` -- the shader, both sampler activations, both
    texture bindings, and the VAO inside `FFGLScreenQuad::Draw` -- CLEARS its
    binding to 0 on exit rather than restoring it, `FFGLScreenQuad::Initialise`
    clears `GL_ARRAY_BUFFER` too, and `FFGLShader::Compile` leaves the program
    at 0. FFGL says a host hands over its context in a default state, so on a
    conforming host the two are the same; on one that is not, the host's
    program, active unit, both units' textures and its vertex array were left
    at 0 for whatever it drew next.

    And the relay REPLACES what is under it -- it writes every pixel, A, B or
    an open contact -- so blending, a depth test, face culling and a scissor
    are switched off while it draws: with a host's additive blend left on, the
    relay was added to the host's framebuffer; with its scissor, the picture
    was clipped; with front faces culled, nothing was drawn at all. Put back as
    found afterwards.

    Declare it BEFORE any Scoped* object, so it is destroyed after them and has
    the last word. Nothing else in the plugin changes GL state -- no
    framebuffer, viewport, clear colour or pixel-store call anywhere -- and
    `rltest --glstate` dirties all of those too, and checks them.
*/
class HostGLState
{
public:
	HostGLState()
	{
		glGetIntegerv( GL_CURRENT_PROGRAM, &program );
		glGetIntegerv( GL_ACTIVE_TEXTURE, &activeTexture );
		glGetIntegerv( GL_VERTEX_ARRAY_BINDING, &vertexArray );
		glGetIntegerv( GL_ARRAY_BUFFER_BINDING, &arrayBuffer );
		for( GLint u = 0; u < kUnits; ++u )
		{
			glActiveTexture( static_cast< GLenum >( GL_TEXTURE0 + u ) );
			glGetIntegerv( GL_TEXTURE_BINDING_2D, &textures[ u ] );
		}
		glActiveTexture( static_cast< GLenum >( activeTexture ) );

		blend       = glIsEnabled( GL_BLEND );
		depthTest   = glIsEnabled( GL_DEPTH_TEST );
		cullFace    = glIsEnabled( GL_CULL_FACE );
		scissorTest = glIsEnabled( GL_SCISSOR_TEST );
		glDisable( GL_BLEND );
		glDisable( GL_DEPTH_TEST );
		glDisable( GL_CULL_FACE );
		glDisable( GL_SCISSOR_TEST );
	}

	~HostGLState()
	{
		for( GLint u = kUnits - 1; u >= 0; --u )
		{
			glActiveTexture( static_cast< GLenum >( GL_TEXTURE0 + u ) );
			glBindTexture( GL_TEXTURE_2D, static_cast< GLuint >( textures[ u ] ) );
		}
		glActiveTexture( static_cast< GLenum >( activeTexture ) );
		glUseProgram( static_cast< GLuint >( program ) );
		glBindVertexArray( static_cast< GLuint >( vertexArray ) );
		glBindBuffer( GL_ARRAY_BUFFER, static_cast< GLuint >( arrayBuffer ) );
		Set( GL_BLEND, blend );
		Set( GL_DEPTH_TEST, depthTest );
		Set( GL_CULL_FACE, cullFace );
		Set( GL_SCISSOR_TEST, scissorTest );
	}

	HostGLState( const HostGLState& )            = delete;
	HostGLState& operator=( const HostGLState& ) = delete;

private:
	static void Set( GLenum cap, GLboolean on )
	{
		if( on )
			glEnable( cap );
		else
			glDisable( cap );
	}

	static constexpr GLint kUnits = 2;///< A on unit 0, B on unit 1
	GLint program       = 0;
	GLint activeTexture = GL_TEXTURE0;
	GLint vertexArray   = 0;
	GLint arrayBuffer   = 0;
	GLint textures[ kUnits ] = {};
	GLboolean blend = GL_FALSE, depthTest = GL_FALSE, cullFace = GL_FALSE, scissorTest = GL_FALSE;
};

} // namespace relay
