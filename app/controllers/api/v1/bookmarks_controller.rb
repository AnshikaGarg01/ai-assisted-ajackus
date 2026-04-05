module Api
  module V1
    class BookmarksController < ApplicationController
      before_action :require_attendee!

      def index
        bookmarks = current_user.bookmarks.includes(:event).order(created_at: :desc)

        render json: bookmarks.map { |bookmark|
          {
            id: bookmark.id,
            created_at: bookmark.created_at,
            event: {
              id: bookmark.event.id,
              title: bookmark.event.title,
              starts_at: bookmark.event.starts_at,
              ends_at: bookmark.event.ends_at,
              city: bookmark.event.city,
              category: bookmark.event.category
            }
          }
        }
      end

      def create
        event = Event.find(params.require(:event_id))
        bookmark = current_user.bookmarks.build(event: event)

        if bookmark.save
          render json: {
            id: bookmark.id,
            created_at: bookmark.created_at,
            event: {
              id: event.id,
              title: event.title,
              starts_at: event.starts_at,
              ends_at: event.ends_at,
              city: event.city,
              category: event.category
            }
          }, status: :created
        else
          render json: { errors: bookmark.errors.full_messages }, status: :unprocessable_entity
        end
      end

      def destroy
        bookmark = current_user.bookmarks.find(params[:id])
        bookmark.destroy
        head :no_content
      end
    end
  end
end
