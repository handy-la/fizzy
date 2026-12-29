class Account::ImportsController < ApplicationController
  layout "public"

  disallow_account_scope only: %i[ new create ]
  allow_unauthorized_access only: :show
  before_action :ensure_import_file_present, only: :create
  before_action :set_import, only: %i[ show ]
  before_action :ensure_accessed_by_owner, only: %i[ show ]

  def new
  end

  def create
    if import = Account::Import.start(identity: Current.identity, file: import_file)
      redirect_to account_import_path(import, script_name: import.account.slug)
    else
      render :new, alert: "Couldn't create account.", status: :unprocessable_entity
    end
  rescue Account::Import::AlreadyInProgressError
    head :too_many_requests
  rescue Account::Import::Admission::Rejected => error
    head error.status
  rescue ZipFile::InvalidFileError, Account::Import::InsufficientStorageSpaceError
    head :unprocessable_entity
  end

  def show
  end

  private
    def ensure_import_file_present
      unless import_file
        redirect_to new_account_import_path, alert: "Please choose a file to import."
      end
    end

    def import_file
      params[:file] if params[:file].is_a?(ActionDispatch::Http::UploadedFile)
    end

    def set_import
      @import = Current.account.imports.find(params[:id])
    end

    def ensure_accessed_by_owner
      head :forbidden unless @import.identity == Current.identity
    end
end
