ActiveSupport.on_load(:active_storage_attachment) do
  include Storage::AttachmentTracking
end

ActiveSupport.on_load(:active_storage_blob) do
  ActiveStorage::DiskController.after_action only: :show do
    expires_in 5.minutes, public: true
  end
end

ActiveSupport.on_load(:action_text_content) do
  # Install our extensions after ActionText::Engine's
  ActiveSupport.on_load(:active_storage_blob) do
    # Ensure all <action-text-attachment>s have a "url" attribute that's a relative
    # path (for portability across host name changes, beta environments, etc).
    def to_rich_text_attributes(*)
      super.merge url: Rails.application.routes.url_helpers.polymorphic_url(self, only_path: true, script_name: Current.account&.slug)
    end
  end
end

# ApplicationRecord calls `configure_replica_connections` to set up connection pools for the
# application models. We want ActiveStorage::Record to use the same pools for transactional
# integrity, proper callback invocation, joins, etc., however ActiveStorage::Record inherits from
# ActiveRecord::Base, not ApplicationRecord. This is how we make Active Storage always use the
# ApplicationRecord connection pool.
ActiveSupport.on_load(:active_storage_record) do
  class << self
    delegate :connection_pool, to: "ApplicationRecord"
  end
end

module ActiveStorageControllerExtensions
  extend ActiveSupport::Concern

  included do
    before_action do
      # Add script_name so that Disk Service will generate correct URLs for uploads
      ActiveStorage::Current.url_options = {
        protocol: request.protocol,
        host: request.host,
        port: request.port,
        script_name: request.script_name
      }
    end
  end
end

module ActiveStorageDirectUploadsControllerExtensions
  extend ActiveSupport::Concern

  included do
    include Authentication
    include Authorization
    include RequestForgeryProtection
    include IdempotencyKeys
  end
end

module ActiveStorageDirectUploadReservations
  def create
    idempotently do
      Storage::UploadReservation.reserve(account: Current.account, identity: Current.identity, attributes: blob_args) do |blob|
        render json: direct_upload_json(blob)
        blob
      end
    end
  rescue Storage::UploadReservation::Rejected => error
    head error.status
  end

  private
    def replay_idempotent_create(blob_id)
      reservation = Storage::UploadReservation.find_by!(blob_id: blob_id, account: Current.account, identity: Current.identity)
      expires_in = (reservation.upload_url_expires_at - Time.current).floor

      if expires_in.positive?
        upload = direct_upload_json(reservation.blob, expires_in: expires_in)
        render json: upload
      else
        head :gone
      end
    end

    def direct_upload_json(blob, expires_in: nil)
      if expires_in
        blob.as_json(root: false, methods: :signed_id).merge(direct_upload: {
          url: blob.service_url_for_direct_upload(expires_in: expires_in),
          headers: blob.service_headers_for_direct_upload
        })
      else
        super(blob)
      end
    end
end

Rails.application.config.to_prepare do
  ActiveStorage::BaseController.include ActiveStorageControllerExtensions
  ActiveStorage::DirectUploadsController.include ActiveStorageDirectUploadsControllerExtensions
  ActiveStorage::DirectUploadsController.prepend ActiveStorageDirectUploadReservations
end
