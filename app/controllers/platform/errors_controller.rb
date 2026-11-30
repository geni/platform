module Platform
  # An address under the engine's mount point that no route matches -- a mistyped link, or a page
  # that has been removed (the License and Credits pages, say).  The catch-all at the end of
  # config/routes.rb sends it here, so it gets a Platform page instead of Rails' routing error.
  class ErrorsController < BaseController

    # Anyone can reach a missing address; a guest shouldn't be sent to log in first.
    skip_before_action :validate_guest_user

    # It changes nothing, so a POST to a missing address is a 404 like any other, rather than the
    # 422 the CSRF check would answer first.
    skip_forgery_protection

    layout Platform::Config.site_info[:platform_layout]

    def not_found
      return head(:not_found) if request.xhr? or !request.format.html?

      render :not_found, status: :not_found
    end

  end # class ErrorsController
end # module Platform
