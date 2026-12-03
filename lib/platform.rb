#--
# Copyright (c) 2011 Michael Berkovich
#
# Permission is hereby granted, free of charge, to any person obtaining
# a copy of this software and associated documentation files (the
# "Software"), to deal in the Software without restriction, including
# without limitation the rights to use, copy, modify, merge, publish,
# distribute, sublicense, and/or sell copies of the Software, and to
# permit persons to whom the Software is furnished to do so, subject to
# the following conditions:
#
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
# MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
# LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
# OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
# WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
#++

require 'platform/engine'

module Platform

  def self.escape_html(string)
    ERB::Util.html_escape(string)
  end

end

# Require core Platform classes to avoid eager loading issues
#
# oauth_hardening is in this list rather than left to autoloading because this branch's engine
# adds only app/models, app/controllers and app/helpers to autoload_paths -- not lib -- so
# Platform::OauthController's `include Platform::OauthHardening` raised
# "uninitialized constant Platform::OauthHardening" at class-definition time, which took the whole
# app down rather than just that endpoint.  The other branches happen to autoload lib and so never
# noticed.  It needs nothing but base64 and openssl, so requiring it here is safe at this point.
require 'platform/oauth_hardening'
# Required here rather than from the gem's own config/application.rb, which is not the file a host
# application boots: nothing loaded it, so the Arel patch it was supposed to install never ran.
require 'core_ext/arel_visitor_compat'
require 'platform/config'
require 'platform/exception'
require 'platform/helper'
require 'platform/simple_string_permissions'
require 'platform/logger'
require 'platform/cache'
require 'platform/random_password_generator'
