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

module Platform
  module Developer
    class AppsController < BaseController

      protect_from_forgery only: [:create, :delete, :update, :version, :reset_secret]

      before_action :validate_application_developer, except: [:index, :new, :create, :version]

      # The attributes the registration form is allowed to set, which is every field
      # _form.html.erb actually posts and nothing else.
      #
      # This list used to be six names long -- :name, :url, :callback_url, :contact_email,
      # :description and :version -- while the form posts twenty-one.  #permit dropped the other
      # fifteen without a word: the API version, the locale, the support URL, the mobile
      # application type, the site domain, the deauthorize callback, the privacy policy and terms
      # of service URLs, and every canvas, iOS and Android field.  A developer filled in their
      # canvas URL and their iOS bundle ID, saved, was told the application had been updated, and
      # got a form back with those fields empty again.
      #
      # The list is also what keeps the capability flags out.  Platform::Application declares them
      # in a #permissions string column, so without it a developer could post
      # application[permissions]=trusted,public_client,... and grant themselves every flag in
      # Platform::Application.permissions -- :trusted skips the consent screen, :no_rate_limit
      # lifts the rate limit, :grant_type_password turns on a flow the help pages promise is
      # reviewed by hand.
      #
      # Client type is deliberately not in this list even though the form now offers it: it writes
      # #permissions, so it goes through #apply_client_type! and the model's own writer instead of
      # riding in on a mass assignment.
      #
      # Kept as one list used by #create, #update and #version, because all three take the same
      # form.
      PERMITTED_APPLICATION_PARAMS = [
        :name, :description, :locale, :contact_email, :support_url, :mobile_application_type,
        :version, :api_version,
        :url, :site_domain,
        :canvas_url, :canvas_name, :auto_resize, :auto_signin,
        :ios_bundle_id, :itunes_app_store_id, :android_key_hash,
        :callback_url, :deauthorize_callback_url, :privacy_policy_url, :terms_of_service_url
      ].freeze

      def index
        @app = Platform::Application.find_by_id(params[:id]) if params[:id]
        @app = nil unless @app and @app.developed_by?(Platform::Config.current_developer)

        @apps = Platform::Application.where(["developer_id=? and parent_id is null", Platform::Config.current_developer.id]).order("updated_at desc")
        unless @app
          @app = @apps.first if @apps.any?
        end

        @menu_app = @app
        @menu_app = @app.parent if @app && @app.parent

        @page_title = tr('Application Details for {app_name}', 'Client application controller title', app_name: Platform.escape_html(@app.name)) if @app
      end

      def new
        @page_title = tr('Register New Application', 'Client application controller title')

        application
        prepare_form
      end

      def create
        if verified_request?
          if application.save
            apply_client_type!(application)

            application.store_icon(params[:new_icon]) unless params[:new_icon].blank?
            application.store_logo(params[:new_logo]) unless params[:new_logo].blank?

            trfn('{app_name} registered', 'Client application controller notice', app_name: Platform.escape_html(application.name))
            redirect_to(action: :index, id: application.id)
          else
            flash[:error] = application.errors.full_messages.join(', ')
            prepare_form
            render action: :new
          end
        end
      end

      def edit
        @page_title = tr('Edit {app_name}', 'Client application controller title', app_name: Platform.escape_html(application.name))
        application.touch
        @languages = Tr8n::Language.locale_options
      end

      def create_version
        @page_title = tr('Version {app_name}', 'Client application controller title', app_name: Platform.escape_html(application.name))
        @current_app = Platform::Application.find(params[:id])
        @app = Platform::Application.new(@current_app.attributes)
        @languages = Tr8n::Language.locale_options
      end

      def version
        old_app = Platform::Application.find(params[:current_version_id])

        if request.post? and verified_request?
          app = Platform::Application.create(application_params.merge(developer: Platform::Config.current_developer))
          apply_client_type!(app)

          if params[:new_icon].blank?
            app.update(icon_id: old_app.icon_id)
          else
            app.store_icon(params[:new_icon])
          end

          if params[:new_logo].blank?
            app.update(logo_id: old_app.logo_id)
          else
            app.store_logo(params[:new_logo])
          end

          old_app.children.each do |child_app|
            child_app.update(parent_id: app.id)
          end

          old_app.update(parent_id: app.id, version: (old_app.version || 1.0))
        end

        redirect_to(action: :index, id: app&.id)
      end

      def update
        if (request.put? or request.post?) and verified_request?
          if application.update(application_params)
            apply_client_type!(application)

            application.store_icon(params[:new_icon]) unless params[:new_icon].blank?
            application.store_logo(params[:new_logo]) unless params[:new_logo].blank?

            application.application_scopes.each do |as|
              as.destroy
            end

            if (params[:scopes])
              params[:scopes].split(",").each do |keyword|
                application.add_scope(keyword)
              end
            end

            trfn('{app_name} updated.', 'Client applicaiton controller notice', app_name: Platform.escape_html(application.name))
            redirect_to(action: :index, id: application.id)
          else
            flash[:error] = application.errors.full_messages.join(', ')
            prepare_form
            render action: :edit
          end
        else
          prepare_form
          render action: :edit
        end
      end

      def delete
        if (request.delete? or request.post?) and verified_request?
          application.destroy
          trfn('{app_name} has been removed.', 'Client application controller notice', app_name: Platform.escape_html(application.name))
        end

        redirect_to action: :index
      end

      def reset_secret
        if request.post? and verified_request?
          application.reset_secret!
          trfn('Secret for {app_name} has been reset.', 'Client application controller notice', app_name: Platform.escape_html(application.name))
        end

        redirect_to action: :index, id: application.id
      end

      def submit
        if request.post? and verified_request?
          application.state ||= "new"
          application.submit!
        end

        redirect_to action: :index, id: application.id
      end

      def lb_scopes
        @options = Platform::Scope.developer_options

        # The scopes this application already holds, as Platform::Scope records, because the view
        # asks `@scopes.include?(option)` to decide which boxes start ticked.
        #
        # This used to be `application.permissions` -- the comma-separated capability-flag *string*
        # column.  include?(a_record) on a String is always false, so no box ever rendered ticked
        # and opening the picker silently cleared every scope the application had.  The two
        # namespaces were crossed right here.
        @scopes = application.scopes
        render layout: false
      end

    private

      def validate_application_developer
        return unless application.id

        unless application.developed_by?(Platform::Config.current_developer)
          trfe("You are not authorized to access this application")
          redirect_to(action: :index)
        end
      end

      def application
        @app ||= begin
          if params.has_key?(:id)
            Platform::Application.find(params[:id])
          elsif params.has_key?(:application)
            Platform::Application.create(application_params.merge(developer: Platform::Config.current_developer))
          else
            Platform::Application.new(contact_email: Platform::Config.user_email(Platform::Config.current_user), version: "1.0")
          end
        end
      end

      # What the form may set, and nothing else.  See PERMITTED_APPLICATION_PARAMS.
      def application_params
        submitted = params.require(:application)
        permitted = submitted.permit(*PERMITTED_APPLICATION_PARAMS)

        # Logged rather than rejected: a stale form or a host application posting an extra field
        # should not fail a registration, but an attempt at a flag column should be visible.
        # action_on_unpermitted_parameters already logs in development and test and is off in
        # production by default, which is the environment where it would matter.
        dropped = submitted.keys.map(&:to_s) - permitted.keys.map(&:to_s)
        unless dropped.empty?
          Platform::Logger.error(
            "APP_PARAMS_DROPPED developer=#{Platform::Config.current_developer.try(:id)} " \
            "keys=#{dropped.sort.join(',')}"
          )
        end

        permitted
      end

      # Client type is the developer's own declaration, not something we grant.
      #
      # RFC 6749 section 2.1: a client that cannot keep a secret is public, and that is a fact
      # about where the application runs, which the developer knows and we do not.  Google,
      # GitHub, Okta and Auth0 all have the developer choose it at registration.
      #
      # Declaring it buys an exemption from client_secret and costs an unconditional PKCE
      # requirement -- both flags move together, which is what stops the declaration from being a
      # free downgrade.  Clearing it drops both.  Nothing else in
      # Platform::Application.permissions is reachable from here: :trusted, :no_rate_limit and
      # :grant_type_password stay admin-only.
      def apply_client_type!(app)
        return unless app and app.errors.empty?

        declared = params[:public_client].to_s == '1'

        # Nothing to do when the declaration already matches, which is also what grandfathers an
        # application an admin flagged public before this field existed: the form renders its box
        # already checked, so re-saving does not quietly add :pkce_required and start rejecting
        # the exchanges it is making today.  Unchecking and re-checking does opt in, which is the
        # developer's own action rather than a side effect of editing an unrelated field.
        return if declared == app.public_client?

        app.public_client(declared)
        app.pkce_required(declared)
        app.save!

        Platform::Logger.info(
          "APP_CLIENT_TYPE app=#{app.id} public_client=#{declared ? 'yes' : 'no'} " \
          "pkce_required=#{declared ? 'yes' : 'no'}"
        )
      end

      def prepare_form
        @languages = Tr8n::Language.locale_options
      end

    end # class AppsController
  end # module Developer
end # module Platform
